# frozen_string_literal: true

require 'asciidoctor'
require 'fileutils'
require_relative 'covers'
require_relative 'draft'
require_relative 'paths'
require_relative 'text_converter'

module MariposaPress
  # Builds self-contained HTML books, plain-text exports, and typographic proofs.
  class Builder
    def initialize(paths, io: $stdout)
      @paths = paths
      @io = io
    end

    def build(include_drafts: false, index_path: nil)
      html(include_drafts: include_drafts, index_path: index_path)
      txt(include_drafts: include_drafts, index_path: index_path)
    end

    def html(include_drafts: false, index_path: nil)
      reader_src = stage_reader
      build_covers(include_drafts: include_drafts)
      included_count = write_manifest(include_drafts: include_drafts, index_path: index_path)

      @paths.book_out.mkpath
      out_html = @paths.book_out / 'index.html'
      rendered = convert_with_warnings_as_errors(
        reader_src,
        attributes: {
          'book-manifest' => 'build/manuscript.adoc',
          'data-uri' => '',
          'imagesdir' => 'manuscript/images'
        }
      )
      out_html.write(rendered, encoding: 'UTF-8')
      @io.puts "html: #{out_html} (#{included_count} chapters, #{mode_label(include_drafts)})"
      out_html
    end

    def txt(include_drafts: false, index_path: nil)
      build_covers(include_drafts: include_drafts)
      @paths.book_out.mkpath
      %w[chapter-*.txt front-cover.txt back-cover.txt epilogue.txt soundtrack.txt index-500.txt].each do |pattern|
        @paths.book_out.glob(pattern).each(&:delete)
      end

      sources = collect_text_sources(include_drafts: include_drafts, index_path: index_path)
      chapter_count = sources.count { |src| src.dirname == @paths.chapters }
      raise 'No published chapters to build (pass -D / --drafts to include drafts).' if chapter_count.zero?

      exported = sources.map do |src|
        stem = src.basename('.adoc').to_s
        stem = "chapter-#{stem}" if src.dirname == @paths.chapters && stem.match?(/\A\d+\z/)
        out_file = @paths.book_out / "#{stem}.txt"
        TextConverter.export_file(src, out_file)
        [src, out_file]
      end

      book_txt = @paths.book_out / 'book.txt'
      assemble_book_txt(exported, book_txt)
      @io.puts "txt:  #{book_txt} (#{chapter_count} chapters, #{mode_label(include_drafts)})"
      book_txt
    end

    def proof
      reader_src = stage_reader
      @paths.proof_out.mkpath
      out_html = @paths.proof_out / 'index.html'
      rendered = convert_with_warnings_as_errors(
        reader_src,
        attributes: { 'proof' => '' }
      )
      out_html.write(rendered, encoding: 'UTF-8')
      @io.puts "proof: #{out_html}"
      out_html
    end

    def status
      pub = 0
      draft = 0
      @paths.chapters.glob('*.adoc').sort.each do |src|
        base = src.basename('.adoc').to_s
        title = src.read(encoding: 'UTF-8')[/^==\s+(.+)$/, 1] || ''
        if Draft.draft?(src)
          @io.puts format('%s  %-9s  %s', base, 'draft', title)
          draft += 1
        else
          @io.puts format('%s  %-9s  %s', base, 'published', title)
          pub += 1
        end
      end
      @io.puts "\n#{pub} published, #{draft} draft (#{pub + draft} total)"
    end

    def clean
      %w[book proof reader manuscript.adoc front-cover.adoc back-cover.adoc].each do |entry|
        FileUtils.rm_rf(@paths.build / entry)
      end
      @io.puts "cleaned: #{@paths.build}"
    end

    def self.scaffold(target_dir, title: 'My Book', subtitle: nil, byline: 'author', io: $stdout)
      root = Pathname(target_dir).expand_path
      (root / 'manuscript' / 'chapters').mkpath
      (root / 'manuscript' / 'images').mkpath

      write_if_missing(root / 'mise.toml', <<~TOML)
        [tools]
        ruby = "4.0"

        [tasks.build]
        description = "Build published HTML and plain-text book"
        run = "mariposa_press build"

        [tasks.drafts]
        description = "Build full manuscript including drafts"
        run = "mariposa_press build -D"
      TOML

      write_if_missing(root / '.gitignore', "/build/\n*.html\n*.txt\n")

      subtitle_line = subtitle ? ":book-subtitle: #{subtitle}\n" : ":book-subtitle: A Book\n"
      write_if_missing(root / 'manuscript' / 'book.adoc', <<~ADOC)
        = #{title}
        #{subtitle_line}:book-byline: #{byline}
        :doctype: book
        :lang: en
        :imagesdir: images
        :figure-caption!:

        include::chapters/01.adoc[]
      ADOC

      write_if_missing(root / 'manuscript' / 'back-cover.adoc', <<~ADOC)
        [.tagline]
        A single sharp line for the back board.
      ADOC

      write_if_missing(root / 'manuscript' / 'chapters' / '01.adoc', <<~ADOC)
        [#chapter-1]
        == Opening

        Start writing here.
      ADOC

      write_if_missing(root / 'manuscript' / 'images' / '.keep', '')
      io.puts "scaffolded: #{root}"
      root
    end

    private

    def self.write_if_missing(path, content)
      path.write(content, encoding: 'UTF-8') unless path.exist?
    end
    private_class_method :write_if_missing

    def mode_label(include_drafts)
      include_drafts ? 'including drafts' : 'published only'
    end

    def stage_reader
      assets = Paths.assets_dir
      reader_dst = @paths.build / 'reader'
      (reader_dst / 'proof').mkpath
      FileUtils.cp(assets / 'reader' / 'reader.css', reader_dst / 'reader.css')
      FileUtils.cp(assets / 'reader' / 'reader.js', reader_dst / 'reader.js')
      FileUtils.cp(assets / 'reader' / 'proof' / 'book.adoc', reader_dst / 'proof' / 'book.adoc')

      (assets / 'reader.adoc').read(encoding: 'UTF-8')
        .gsub(':stylesheet: reader/reader.css', ':stylesheet: build/reader/reader.css')
        .gsub('include::reader/', 'include::build/reader/')
    end

    def build_covers(include_drafts:)
      @paths.build.mkpath
      covers = Covers.load(@paths.manuscript, include_drafts: include_drafts)
      %w[front back].each do |side|
        fragment = @paths.build / "#{side}-cover.adoc"
        body = covers.public_send(side)
        if body
          fragment.write(body, encoding: 'UTF-8')
        elsif fragment.file?
          fragment.delete
        end
      end
    end

    def write_manifest(include_drafts:, index_path:)
      @paths.build.mkpath
      header = @paths.book.read(encoding: 'UTF-8').split(/\R\R/, 2).first
      lines = [header, '', 'include::{docdir}/build/front-cover.adoc[]', '']

      if include_file?(@paths.frontispiece, include_drafts: include_drafts)
        lines << 'include::{docdir}/manuscript/frontispiece.adoc[]' << ''
      end

      included = 0
      @paths.chapters.glob('*.adoc').sort.each do |src|
        next unless include_file?(src, include_drafts: include_drafts)

        lines << "include::{docdir}/#{relative_to_root(src)}[]" << ''
        included += 1
      end
      raise 'No published chapters to build (pass -D / --drafts to include drafts).' if included.zero?

      [@paths.epilogue, @paths.soundtrack].each do |extra|
        lines << "include::{docdir}/#{relative_to_root(extra)}[]" << '' if include_file?(extra, include_drafts: include_drafts)
      end

      resolved_index = resolve_index(index_path)
      if resolved_index && include_file?(resolved_index, include_drafts: include_drafts)
        lines << "include::{docdir}/#{relative_to_root(resolved_index)}[]" << ''
      end

      lines << 'include::{docdir}/build/back-cover.adoc[]' << '' if (@paths.build / 'back-cover.adoc').file?

      (@paths.build / 'manuscript.adoc').write(lines.join("\n"), encoding: 'UTF-8')
      included
    end

    def collect_text_sources(include_drafts:, index_path:)
      sources = []
      front = @paths.build / 'front-cover.adoc'
      sources << front if front.file?
      @paths.chapters.glob('*.adoc').sort.each do |src|
        sources << src if include_file?(src, include_drafts: include_drafts)
      end
      [@paths.epilogue, @paths.soundtrack].each do |extra|
        sources << extra if include_file?(extra, include_drafts: include_drafts)
      end
      resolved_index = resolve_index(index_path)
      sources << resolved_index if resolved_index && include_file?(resolved_index, include_drafts: include_drafts)
      back = @paths.build / 'back-cover.adoc'
      sources << back if back.file?
      sources
    end

    def assemble_book_txt(exported, destination)
      chunks = exported.map { |_, file| file.read(encoding: 'UTF-8').rstrip }
      destination.write("#{chunks.join("\n\n")}\n", encoding: 'UTF-8')
    end

    def resolve_index(index_path)
      if index_path
        p = Pathname(index_path)
        return p.absolute? ? p : (@paths.root / p)
      end
      default_index = @paths.manuscript / 'index-500.adoc'
      default_index if default_index.file?
    end

    def include_file?(path, include_drafts:)
      path.file? && (include_drafts || !Draft.draft?(path))
    end

    def relative_to_root(path)
      path.expand_path.relative_path_from(@paths.root).to_s
    end

    def convert_with_warnings_as_errors(source, attributes:)
      logger = Asciidoctor::MemoryLogger.new
      previous = Asciidoctor::LoggerManager.logger
      Asciidoctor::LoggerManager.logger = logger
      html = Asciidoctor.convert(
        source,
        safe: :safe,
        base_dir: @paths.root.to_s,
        standalone: true,
        attributes: attributes.merge('docdir' => @paths.root.to_s)
      )
      problems = logger.messages.select { |m| %i[WARN ERROR FATAL].include?(m[:severity]) }
      unless problems.empty?
        summary = problems.map { |m| "#{m[:severity]}: #{m[:message]}" }.join("\n")
        raise "Asciidoctor build failed:\n#{summary}"
      end
      html
    ensure
      Asciidoctor::LoggerManager.logger = previous if previous
    end
  end
end
