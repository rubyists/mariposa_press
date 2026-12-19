# frozen_string_literal: true

require 'yaml'

module Rubyists
  module MariposaPress
    module Archive
      # Maps manuscript chapter numbers to archive item numbers from `chapters.yml`.
      class ChapterMap
        # Pattern matching inclusive range strings like `1..10`.
        RANGE = /\A(\d+)\.\.(\d+)\z/

        # Loads a chapter map YAML file, returning an empty map if the file is absent.
        #
        # @param path [Pathname, nil] Path to `chapters.yml`.
        #
        # @return [ChapterMap]
        def self.load(path)
          raw = path&.file? ? (YAML.safe_load_file(path) || {}) : {}
          new(raw.transform_keys { |key| Integer(key) }.transform_values { |val| expand(val) })
        end

        # Expands an array of integer or range entries into a flat integer list.
        #
        # @param entries [Array<Integer, String>, Integer, String] Raw chapter mapping entries.
        #
        # @return [Array<Integer>]
        def self.expand(entries)
          Array(entries).flat_map { |entry| expand_entry(entry) }
        end

        # Expands a single integer or range string entry.
        #
        # @param entry [Integer, String] Single entry.
        #
        # @return [Array<Integer>]
        def self.expand_entry(entry)
          entry.is_a?(Integer) ? [entry] : expand_range(entry)
        end

        # Parses an inclusive range string such as `"1..10"` into an integer array.
        #
        # @param entry [String] Range specification.
        #
        # @return [Array<Integer>]
        def self.expand_range(entry)
          match = entry.to_s.strip.match(RANGE)
          raise ArgumentError, "Invalid chapter_map entry: #{entry.inspect}" unless match

          lo, hi = match.captures.map(&:to_i)
          raise ArgumentError, "Invalid chapter_map entry: #{entry.inspect}" if lo > hi

          (lo..hi).to_a
        end

        # Initializes a chapter map from integer-keyed chapter assignments.
        #
        # @param chapters [Hash{Integer => Array<Integer>}] Chapter-to-items map.
        def initialize(chapters)
          @chapters = chapters
        end

        # Returns mapped archive item numbers for `chapter_number`.
        #
        # @param chapter_number [Integer] Manuscript chapter number.
        #
        # @return [Array<Integer>]
        def numbers_for(chapter_number) = @chapters.fetch(chapter_number, [])

        # Returns a reverse index mapping each archive item number (`<= max_number`) to its chapters.
        #
        # @param max_number [Integer] Maximum published archive item number.
        #
        # @return [Hash{Integer => Array<Integer>}]
        def assignments(max_number)
          @chapters.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(chapter, nums), by_num|
            nums.each { |num| by_num[num] << chapter if num <= max_number }
          end
        end
      end
    end
  end
end
