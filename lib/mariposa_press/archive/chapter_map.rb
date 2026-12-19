# frozen_string_literal: true

require 'yaml'

module MariposaPress
  module Archive
    # Maps manuscript chapter numbers to archive item numbers from chapters.yml.
    class ChapterMap
      RANGE = /\A(\d+)\.\.(\d+)\z/

      def self.load(path)
        raw = path&.file? ? (YAML.safe_load_file(path) || {}) : {}
        new(raw.transform_keys { |k| Integer(k) }.transform_values { |v| expand(v) })
      end

      def self.expand(entries)
        Array(entries).flat_map { |entry| expand_entry(entry) }
      end

      def self.expand_entry(entry)
        entry.is_a?(Integer) ? [entry] : expand_range(entry)
      end

      def self.expand_range(entry)
        lo, hi = entry.to_s.strip.match(RANGE)&.captures&.map(&:to_i)
        raise ArgumentError, "Invalid chapter_map entry: #{entry.inspect}" unless lo && hi && lo <= hi

        (lo..hi).to_a
      end

      def initialize(chapters)
        @chapters = chapters
      end

      def numbers_for(chapter_number)
        @chapters.fetch(chapter_number, [])
      end

      def assignments(max_number)
        @chapters.each_with_object(Hash.new { |h, k| h[k] = [] }) do |(ch, nums), by_num|
          nums.each { |n| by_num[n] << ch if n <= max_number }
        end
      end
    end
  end
end
