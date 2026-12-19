# frozen_string_literal: true

require 'fileutils'
require_relative 'archive/auditor'
require_relative 'archive/index_renderer'
require_relative 'asciidoctor_runner'
require_relative 'builder/manifest_writer'
require_relative 'builder/reader_stager'
require_relative 'builder/scaffolder'
require_relative 'builder/text_exporter'
require_relative 'config'
require_relative 'covers'
require_relative 'draft'

module Rubyists
  module MariposaPress
    # Builds self-contained HTML books, companion pages, plain-text exports, and typographic proofs.
    class Builder
      # Generated entries removed inside `build/` by {#clean} (never deletes `build/data/`).
      CLEAN_ENTRIES = %w[book proof reader manuscript.adoc front-cover.adoc back-cover.adoc].freeze

      # Scaffolds a new book project via {BuilderSupport::Scaffolder}.
      #
      # @param target_dir [String, Pathname] Destination directory.
      # @param title [String] Book title.
      # @param subtitle [String, nil] Optional subtitle.
      # @param byline [String] Author byline.
      # @param io [IO] Output stream.
      #
      # @return [Pathname]
      def self.scaffold(target_dir, title: 'My Book', subtitle: nil, byline: 'author', io: $stdout)
        BuilderSupport::Scaffolder.call(target_dir, title:, subtitle:, byline:, io:)
      end

      # Initializes a book builder composing staging, manifest, and text export collaborators.
      #
      # @param paths [Paths] Book paths.
      # @param config [Config, nil] Optional loaded configuration.
      # @param io [IO] Standard output stream.
      # @param err [IO] Standard error stream.
      def initialize(paths, config: nil, io: $stdout, err: $stderr)
        @paths = paths
        @config = config || Config.load(paths.root)
        @io = io
        @err = err
        @stager = BuilderSupport::ReaderStager.new(paths)
        @manifest = BuilderSupport::ManifestWriter.new(paths:, config: @config)
        @exporter = BuilderSupport::TextExporter.new(paths)
      end

      # Runs index refresh (if configured), HTML build, plain-text export, and archive audit.
      #
      # @param include_drafts [Boolean] Whether drafts are included.
      # @param index_path [Pathname, String, nil] Optional index override.
      #
      # @return [void]
      def build(include_drafts: false, index_path: nil)
        resolved = ensure_index(include_drafts:, index_path:, force: true)
        html(include_drafts:, index_path: resolved, skip_index_gen: true)
        txt(include_drafts:, index_path: resolved, skip_index_gen: true)
        verify_archive! if @config.archive?
      end

      # Builds the single-file interactive HTML reader and any configured companion pages.
      #
      # @param include_drafts [Boolean] Whether drafts are included.
      # @param index_path [Pathname, String, nil] Optional index override.
      # @param skip_index_gen [Boolean] Skip redundant index refresh when called from {#build}.
      #
      # @return [Pathname] Path to `index.html`.
      def html(include_drafts: false, index_path: nil, skip_index_gen: false)
        resolved = skip_index_gen ? index_path : ensure_index(include_drafts:, index_path:)
        Covers.write_fragments(@paths, include_drafts:)
        count = @manifest.write_manifest(include_drafts:, index_path: resolved)
        out_html = render_reader_html
        compile_pages
        @io.puts "html: #{out_html} (#{count} chapters, #{mode_label(include_drafts)})"
        out_html
      end

      # Exports individual `.txt` files and an assembled `book.txt`.
      #
      # @param include_drafts [Boolean] Whether drafts are included.
      # @param index_path [Pathname, String, nil] Optional index override.
      # @param skip_index_gen [Boolean] Skip redundant index refresh when called from {#build}.
      #
      # @return [Pathname] Path to `book.txt`.
      def txt(include_drafts: false, index_path: nil, skip_index_gen: false)
        resolved = skip_index_gen ? index_path : ensure_index(include_drafts:, index_path:)
        Covers.write_fragments(@paths, include_drafts:)
        sources = @manifest.text_sources(include_drafts:, index_path: resolved)
        book_txt, count = @exporter.export(sources)
        @io.puts "txt:  #{book_txt} (#{count} chapters, #{mode_label(include_drafts)})"
        book_txt
      end

      # Builds the non-private typographic proof HTML (`build/proof/index.html`).
      #
      # @return [Pathname]
      def proof
        @paths.proof_out.mkpath
        out_html = @paths.proof_out / 'index.html'
        rendered = AsciidoctorRunner.convert_string(@stager.stage, base_dir: @paths.root, attributes: { 'proof' => '' })
        out_html.write(rendered, encoding: 'UTF-8')
        @io.puts "proof: #{out_html}"
        out_html
      end

      # Prints published vs. draft status for every chapter file.
      #
      # @return [void]
      def status
        counts = { published: 0, draft: 0 }
        @paths.chapters.glob('*.adoc').sort.each { |src| report_chapter_status(src, counts) }
        @io.puts "\n#{counts[:published]} published, #{counts[:draft]} draft (#{counts.values.sum} total)"
      end

      # Removes generated build artifacts while preserving `build/data/` and user files.
      #
      # @return [void]
      def clean
        entries = CLEAN_ENTRIES.dup
        draft_idx = @config.archive? ? @config.archive_draft_index_output : nil
        entries << draft_idx.basename.to_s if draft_idx && draft_idx.dirname == @paths.build
        entries.uniq.each { |entry| FileUtils.rm_rf(@paths.build / entry) }
        @io.puts "cleaned: #{@paths.build}"
      end

      private

      # @param include_drafts [Boolean] Draft mode flag.
      # @return [String]
      def mode_label(include_drafts) = include_drafts ? 'including drafts' : 'published only'

      # Runs the configured archive auditor and raises if issues are found.
      #
      # @return [void]
      def verify_archive!
        raise 'Archive audit failed.' unless Archive::Auditor.new(paths: @paths, config: @config).check(io: @io, err: @err).ok?
      end

      # Regenerates the archive index when configured and required.
      #
      # @param include_drafts [Boolean] Draft mode flag.
      # @param index_path [Pathname, String, nil] Explicit override.
      # @param force [Boolean] Force regeneration even when file exists.
      #
      # @return [Pathname, String, nil]
      def ensure_index(include_drafts:, index_path:, force: false)
        return index_path if index_path || !@config.archive?

        target = include_drafts ? @config.archive_draft_index_output : @config.archive_index_output
        if refresh_index?(target, include_drafts:, force:)
          Archive::IndexRenderer.for_project(paths: @paths, config: @config).write(target, include_drafts:, io: @io)
        end
        target
      end

      # Reports whether the archive index should be regenerated for the current build.
      #
      # @param target [Pathname] Target index file.
      # @param include_drafts [Boolean] Draft mode flag.
      # @param force [Boolean] Force regeneration flag.
      #
      # @return [Boolean]
      def refresh_index?(target, include_drafts:, force:)
        @config.archive_posts_dir&.directory? && (force || include_drafts || !target.file?)
      end

      # Renders `build/manuscript.adoc` through `reader.adoc` into `index.html`.
      #
      # @return [Pathname]
      def render_reader_html
        @paths.book_out.mkpath
        out_html = @paths.book_out / 'index.html'
        attrs = { 'book-manifest' => 'build/manuscript.adoc', 'data-uri' => '', 'imagesdir' => 'manuscript/images' }
        out_html.write(AsciidoctorRunner.convert_string(@stager.stage, base_dir: @paths.root, attributes: attrs), encoding: 'UTF-8')
        out_html
      end

      # Compiles configured standalone companion pages into the book output directory.
      #
      # @return [void]
      def compile_pages
        @config.pages.each do |page|
          next unless page[:source]&.file?

          dst = @paths.book_out / page[:output]
          dst.dirname.mkpath
          dst.write(AsciidoctorRunner.convert_file(page[:source], standalone: true), encoding: 'UTF-8')
        end
      end

      # Prints status for a single chapter and increments counts.
      #
      # @param src [Pathname] Chapter file.
      # @param counts [Hash{Symbol => Integer}] Running tally hash.
      #
      # @return [void]
      def report_chapter_status(src, counts)
        state = Draft.draft?(src) ? :draft : :published
        counts[state] += 1
        title = src.read(encoding: 'UTF-8')[/^==\s+(.+)$/, 1] || ''
        @io.puts format('%<base>s  %<state>-9s  %<title>s', base: src.basename('.adoc'), state:, title:)
      end
    end
  end
end
