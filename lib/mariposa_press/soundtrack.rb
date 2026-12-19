# frozen_string_literal: true

require 'fileutils'
require_relative 'archive/book'
require_relative 'archive/chapter_map'
require_relative 'archive/collection'
require_relative 'draft'
require_relative 'soundtrack/card_extractor'
require_relative 'soundtrack/renderer'
require_relative 'soundtrack/share_loader'

module Rubyists
  module MariposaPress
    # Coordinates generation of the curated manuscript soundtrack appendix and full share archive.
    class SoundtrackGenerator
      # Initializes a soundtrack generator from book paths and `mariposa.yml` config.
      #
      # @param paths [Paths] Book paths.
      # @param config [Config] Book configuration.
      # @param io [IO] Output stream.
      def initialize(paths:, config:, io: $stdout)
        @paths = paths
        @config = config
        @io = io
        @opts = config.soundtrack || {}
        @soundtrack_out = config.resolve_path(@opts.fetch('output', 'manuscript/soundtrack.adoc'))
        @archive_out = config.resolve_path(@opts.fetch('archive_output', 'reference/soundtrack-archive.adoc'))
      end

      # Generates the archive companion document (when share logs exist) and curated appendix.
      #
      # @return [void]
      def run
        chapters, collection, chapter_map = load_book_context
        loader = build_share_loader
        windows = loader.build_windows(chapters, collection:, chapter_map:)
        shares = loader.load_shares
        write_archive(loader.group_by_chapter(shares, windows), shares) if shares.any? && @archive_out
        write_curated(chapters, windows, shares)
      end

      private

      # Loads manuscript chapters along with optional archive collection and chapter map.
      #
      # @return [Array(Array<Archive::Chapter>, Archive::Collection, Archive::ChapterMap)]
      def load_book_context
        collection = load_collection
        chapter_map = @config.archive? ? Archive::ChapterMap.load(@config.archive_chapter_map) : nil
        chapters = Archive::Book.load(paths: @paths, covers: collection&.covers).chapters(include_drafts: true)
        [chapters, collection, chapter_map]
      end

      # Loads the archive post collection when archive configuration is present.
      #
      # @return [Archive::Collection, nil]
      def load_collection
        return nil unless @config.archive?

        Archive::Collection.load(
          posts_dir: @config.archive_posts_dir,
          static_dir: @config.archive_static_dir,
          goal: @config.archive_goal,
        )
      end

      # Constructs the configured {Soundtrack::ShareLoader}.
      #
      # @return [Soundtrack::ShareLoader]
      def build_share_loader
        Soundtrack::ShareLoader.new(
          source: @config.resolve_path(@opts.fetch('source', 'build/data/spotify.txt')),
          cache_path: @config.resolve_path(@opts.fetch('cache', 'build/data/spotify-resolved.json')),
          senders: string_map('senders'),
          artist_masks: string_map('artist_masks'),
          min_chapter: Integer(@opts.fetch('min_chapter', 1)),
        )
      end

      # Normalizes an optional config hash to `Hash{String => String}`.
      #
      # @param key [String] Soundtrack option key.
      #
      # @return [Hash{String => String}]
      def string_map(key) = (@opts[key] || {}).transform_keys(&:to_s).transform_values(&:to_s)

      # Writes the full soundtrack share archive AsciiDoc file.
      #
      # @param grouped [Array] Chapter-grouped shares.
      # @param shares [Array<Soundtrack::Share>] All shares.
      #
      # @return [void]
      def write_archive(grouped, shares)
        unique = shares.map(&:url).uniq.size
        content = renderer.render_archive(grouped, total: shares.size, unique:)
        write_file(@archive_out, content)
        @io.puts "archive:    #{@archive_out} (#{shares.size} shares, #{unique} unique links across #{grouped.size} chapters)"
      end

      # Writes the curated manuscript soundtrack appendix AsciiDoc file.
      #
      # @param chapters [Array<Archive::Chapter>] Manuscript chapters.
      # @param windows [Array<Soundtrack::Window>] Chapter date windows.
      # @param shares [Array<Soundtrack::Share>] Parsed shares.
      #
      # @return [void]
      def write_curated(chapters, windows, shares)
        cards = Soundtrack::CardExtractor.new(shares:, windows:, artist_masks: string_map('artist_masks')).extract(chapters)
        grouped = cards.group_by(&:chapter)
        keep_draft = @soundtrack_out.file? && Draft.draft?(@soundtrack_out)
        write_file(@soundtrack_out, renderer.render_curated(grouped, shares_count: shares.size, keep_draft:))
        @io.puts "soundtrack: #{@soundtrack_out} (#{cards.size} curated songs across #{grouped.size} chapters)"
      end

      # @return [Soundtrack::Renderer] Configured AsciiDoc renderer.
      def renderer = @renderer ||= Soundtrack::Renderer.new(@opts)

      # Writes UTF-8 content to `path`, creating parent directories as needed.
      #
      # @param path [Pathname] Destination file path.
      # @param content [String] File content.
      #
      # @return [void]
      def write_file(path, content)
        FileUtils.mkdir_p(path.dirname)
        path.write(content, encoding: 'UTF-8')
      end
    end
  end
end
