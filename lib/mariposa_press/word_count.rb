# frozen_string_literal: true

require 'asciidoctor'

module MariposaPress
  # Counts visible prose and quoted monospace excerpt words across numeric chapters and epilogue.
  module WordCount
    NUMERIC_STEM = /\A\d+\z/
    EXCERPT_LANGUAGES = %w[rambling poem].freeze
    EXCLUDED_ROLES = %w[gallery-meta gallery-summary song].freeze

    def self.excluded?(block)
      node = block
      while node&.respond_to?(:roles)
        return true if node.roles.intersect?(EXCLUDED_ROLES)

        node = node.parent
      end
      false
    end

    def self.count(path)
      return 0 unless File.file?(path.to_s)

      doc = Asciidoctor.load_file(path.to_s, safe: :safe, attributes: %w[plain-text figure-caption!])
      prose = doc.find_by(context: :paragraph).reject { |block| excluded?(block) }
      excerpts = doc.find_by(context: :listing).select do |block|
        EXCERPT_LANGUAGES.include?(block.attr('language'))
      end
      (prose + excerpts).sum { |block| block.source.split.size }
    end

    def self.report(paths, by_chapter: false, target: nil, io: $stdout)
      body = paths.chapters.glob('*.adoc').sort.sum do |file|
        number = file.basename('.adoc').to_s
        next 0 unless number.match?(NUMERIC_STEM)

        words = count(file)
        io.puts "Chapter #{number}  #{words}" if by_chapter
        words
      end
      ending = count(paths.epilogue)
      total = body + ending

      if target
        gap = target - total
        io.puts "#{body} chapter words + #{ending} epilogue words = #{total} of #{target}"
        io.puts(gap.zero? ? 'On target.' : "#{gap.abs} words #{gap.positive? ? 'remaining' : 'over target'}.")
      else
        io.puts "#{body} chapter words + #{ending} epilogue words = #{total} total words"
      end
      total
    end
  end
end
