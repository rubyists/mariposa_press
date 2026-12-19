# frozen_string_literal: true

require_relative '../text_converter'

module Rubyists
  module MariposaPress
    module BuilderSupport
      # Exports AsciiDoc book sources to individual `.txt` files and an assembled `book.txt`.
      class TextExporter
        # Glob patterns of generated text artifacts cleared before each export.
        STALE_PATTERNS = %w[chapter-*.txt front-cover.txt back-cover.txt epilogue.txt soundtrack.txt index*.txt].freeze

        # Initializes a plain-text exporter for book {Paths}.
        #
        # @param paths [Paths] Book paths.
        def initialize(paths)
          @paths = paths
        end

        # Exports every source in `sources` and returns `[book_txt_path, chapter_count]`.
        #
        # @param sources [Array<Pathname>] Ordered AsciiDoc source files.
        #
        # @return [Array(Pathname, Integer)]
        def export(sources)
          @paths.book_out.mkpath
          clear_stale_outputs
          chapter_count = sources.count { |src| src.dirname == @paths.chapters }
          raise 'No published chapters to build (pass -D / --drafts to include drafts).' if chapter_count.zero?

          files = sources.map { |src| export_one(src) }
          [assemble_book(files), chapter_count]
        end

        private

        # Deletes stale generated `.txt` files from the book output directory.
        #
        # @return [void]
        def clear_stale_outputs
          STALE_PATTERNS.each { |pattern| @paths.book_out.glob(pattern).each(&:delete) }
        end

        # Exports one AsciiDoc source file and returns its destination `.txt` path.
        #
        # @param src [Pathname] Source AsciiDoc path.
        #
        # @return [Pathname]
        def export_one(src)
          stem = output_stem(src)
          out_file = @paths.book_out / "#{stem}.txt"
          TextConverter.export_file(src, out_file)
          out_file
        end

        # Prefixes numeric chapter stems with `chapter-`.
        #
        # @param src [Pathname] Source file.
        #
        # @return [String]
        def output_stem(src)
          stem = src.basename('.adoc').to_s
          src.dirname == @paths.chapters && stem.match?(/\A\d+\z/) ? "chapter-#{stem}" : stem
        end

        # Joins exported text files into `book.txt`.
        #
        # @param files [Array<Pathname>] Exported `.txt` paths.
        #
        # @return [Pathname]
        def assemble_book(files)
          destination = @paths.book_out / 'book.txt'
          chunks = files.map { |file| file.read(encoding: 'UTF-8').rstrip }
          destination.write("#{chunks.join("\n\n")}\n", encoding: 'UTF-8')
          destination
        end
      end
    end
  end
end
