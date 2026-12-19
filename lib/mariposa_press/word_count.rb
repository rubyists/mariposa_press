# frozen_string_literal: true

require 'asciidoctor'

module Rubyists
  module MariposaPress
    # Counts visible prose and quoted monospace excerpt words across numeric chapters and epilogue.
    module WordCount
      # Pattern matching numeric chapter filenames.
      NUMERIC_STEM = /\A\d+\z/

      # Source block languages counted as quoted literary excerpts.
      EXCERPT_LANGUAGES = %w[rambling poem].freeze

      # Block roles excluded from prose word counts.
      EXCLUDED_ROLES = %w[gallery-meta gallery-summary song].freeze

      module_function

      # Reports whether `block` or any ancestor carries an excluded role.
      #
      # @param block [Asciidoctor::AbstractNode] Candidate node.
      #
      # @return [Boolean]
      def excluded?(block)
        node = block
        while node.respond_to?(:roles)
          return true if node.roles.intersect?(EXCLUDED_ROLES)

          node = node.parent
        end
        false
      end

      # Counts prose and excerpt words in a single AsciiDoc file.
      #
      # @param path [Pathname, String] AsciiDoc file path.
      #
      # @return [Integer]
      def count(path)
        return 0 unless File.file?(path.to_s)

        doc = Asciidoctor.load_file(path.to_s, safe: :safe, attributes: %w[plain-text figure-caption!])
        countable_blocks(doc).sum { |block| block.source.split.size }
      end

      # Prints a word count summary across numeric chapters and optional epilogue.
      #
      # @param paths [Paths] Book paths.
      # @param by_chapter [Boolean] Whether to print per-chapter counts.
      # @param target [Integer, nil] Optional word count target.
      # @param io [IO] Output stream.
      #
      # @return [Integer] Total word count.
      def report(paths, by_chapter: false, target: nil, io: $stdout)
        body = sum_chapters(paths.chapters, by_chapter:, io:)
        ending = count(paths.epilogue)
        write_summary(body:, ending:, target:, io:)
        body + ending
      end

      # Collects countable prose paragraphs and quoted excerpt listings from a document.
      #
      # @param doc [Asciidoctor::Document] Loaded document.
      #
      # @return [Array<Asciidoctor::Block>]
      def countable_blocks(doc)
        prose = doc.find_by(context: :paragraph).reject { |block| excluded?(block) }
        excerpts = doc.find_by(context: :listing).select { |block| EXCERPT_LANGUAGES.include?(block.attr('language')) }
        prose + excerpts
      end

      # Sums words across numeric chapter files, optionally printing each chapter count.
      #
      # @param chapters_dir [Pathname] Chapters directory.
      # @param by_chapter [Boolean] Whether to print per-chapter counts.
      # @param io [IO] Output stream.
      #
      # @return [Integer]
      def sum_chapters(chapters_dir, by_chapter:, io:)
        numeric_chapters(chapters_dir).sum do |file|
          words = count(file)
          io.puts "Chapter #{file.basename('.adoc')}  #{words}" if by_chapter
          words
        end
      end

      # Returns sorted numeric chapter paths.
      #
      # @param chapters_dir [Pathname] Chapters directory.
      #
      # @return [Array<Pathname>]
      def numeric_chapters(chapters_dir)
        chapters_dir.glob('*.adoc').sort.select { |file| file.basename('.adoc').to_s.match?(NUMERIC_STEM) }
      end

      # Writes the total summary and optional target delta to `io`.
      #
      # @param body [Integer] Chapter word total.
      # @param ending [Integer] Epilogue word total.
      # @param target [Integer, nil] Target word count.
      # @param io [IO] Output stream.
      #
      # @return [void]
      def write_summary(body:, ending:, target:, io:)
        total = body + ending
        return io.puts("#{body} chapter words + #{ending} epilogue words = #{total} total words") unless target

        io.puts "#{body} chapter words + #{ending} epilogue words = #{total} of #{target}"
        io.puts target_delta(target - total)
      end

      # Formats the gap against a word count target.
      #
      # @param gap [Integer] Remaining words (`target - total`).
      #
      # @return [String]
      def target_delta(gap)
        return 'On target.' if gap.zero?

        "#{gap.abs} words #{gap.positive? ? 'remaining' : 'over target'}."
      end
    end
  end
end
