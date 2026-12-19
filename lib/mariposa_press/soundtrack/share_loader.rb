# frozen_string_literal: true

require 'date'
require 'json'
require_relative '../spotify/url'
require_relative 'models'

module Rubyists
  module MariposaPress
    module Soundtrack
      # Loads timestamped Spotify shares from a text log and builds chapter date windows.
      class ShareLoader
        # Pattern matching chat export lines (`M/D/YY, HH:MM - Sender: body`).
        LINE_RE = %r{\A(\d+)/(\d+)/(\d+),\s*(\d+:\d+)\s*-\s*([^:]+):\s*(.*)\z}

        # Initializes a share loader with sender and artist display mappings.
        #
        # @param source [Pathname, nil] Share log file path.
        # @param cache_path [Pathname, nil] Resolved Spotify JSON cache path.
        # @param senders [Hash{String => String}] Raw sender name to display alias map.
        # @param artist_masks [Hash{String => String}] Raw artist name to display alias map.
        # @param min_chapter [Integer] Earliest chapter eligible for soundtrack windows.
        def initialize(source:, cache_path:, senders: {}, artist_masks: {}, min_chapter: 1)
          @source = source
          @cache_path = cache_path
          @senders = senders
          @artist_masks = artist_masks
          @min_chapter = min_chapter
        end

        # Parses all Spotify shares from the configured log and metadata cache.
        #
        # @return [Array<Share>]
        def load_shares
          return [] unless @source&.file? && @cache_path&.file?

          cache = JSON.parse(@cache_path.read(encoding: 'UTF-8'))
          parse_log(cache)
        end

        # Builds chronologically ordered chapter date windows from archive dates.
        #
        # @param chapters [Array<Archive::Chapter>] Manuscript chapters.
        # @param collection [Archive::Collection, nil] Archive post collection.
        # @param chapter_map [Archive::ChapterMap, nil] Chapter-to-post mapping.
        #
        # @return [Array<Window>]
        def build_windows(chapters, collection:, chapter_map:)
          return [] unless collection && chapter_map

          raw = chapters.filter_map { |ch| raw_window(ch, collection, chapter_map) }
            .sort_by { |win| [win[:start_date], win[:chapter].number] }
          finalize_windows(raw)
        end

        # Groups shares chronologically by their owning chapter window.
        #
        # @param shares [Array<Share>] Parsed shares.
        # @param windows [Array<Window>] Chapter windows.
        #
        # @return [Array<Array(Archive::Chapter, Array<Share>)>]
        def group_by_chapter(shares, windows)
          return [[nil, shares]] if windows.empty?

          grouped = shares.group_by { |share| Soundtrack.chapter_for(share.date, windows) }
          grouped.sort_by { |chapter, _| chapter.number }
        end

        private

        # Scans the share log line-by-line, tracking active date and sender context.
        #
        # @param cache [Hash] Parsed Spotify cache JSON.
        #
        # @return [Array<Share>]
        def parse_log(cache)
          state = { date: nil, sender: nil, shares: [] }
          File.foreach(@source, encoding: 'UTF-8', chomp: true) { |line| parse_line(line, cache, state) }
          state[:shares]
        end

        # Updates active sender/date state and extracts any Spotify URLs on `line`.
        #
        # @param line [String] Raw log line.
        # @param cache [Hash] Parsed Spotify cache JSON.
        # @param state [Hash] Mutable parser state.
        #
        # @return [void]
        def parse_line(line, cache, state)
          body = extract_header(line, state)
          return unless state[:date]

          Spotify::Url.extract_from_line(body).each do |norm|
            state[:shares] << build_share(norm, cache, state[:date], state[:sender])
          end
        end

        # Parses a timestamped line header when present and returns the message body.
        #
        # @param line [String] Raw log line.
        # @param state [Hash] Mutable parser state.
        #
        # @return [String]
        def extract_header(line, state)
          match = line.match(LINE_RE)
          return line unless match

          state[:date] = Date.new(2000 + match[3].to_i, match[1].to_i, match[2].to_i)
          raw_sender = match[5].strip
          state[:sender] = @senders.fetch(raw_sender, raw_sender)
          match[6]
        end

        # Constructs a {Share} value object from a normalized URL and cache metadata.
        #
        # @param norm [String] Normalized Spotify URL.
        # @param cache [Hash] Spotify metadata cache.
        # @param date [Date] Share date.
        # @param sender [String] Normalized sender alias.
        #
        # @return [Share]
        def build_share(norm, cache, date, sender)
          canonical, meta = lookup_meta(norm, cache)
          type = meta['type'] || Spotify::Url.parse_type_id(canonical)&.first || 'track'
          title = meta['title'].to_s.strip
          title = canonical.split('/').last if title.empty?
          artist = mask_artist(meta['artist'].to_s.strip)
          Share.new(date:, sender:, url: canonical, type:, title:, artist:)
        end

        # Looks up canonical URL and metadata hash from `cache`.
        #
        # @param norm [String] Normalized Spotify URL.
        # @param cache [Hash] Spotify metadata cache.
        #
        # @return [Array(String, Hash)]
        def lookup_meta(norm, cache)
          meta = cache[norm] || {}
          canonical = meta['url'] || norm
          [canonical, cache[canonical] || meta]
        end

        # Maps a raw artist string through configured artist display masks.
        #
        # @param raw [String] Raw artist string.
        #
        # @return [String]
        def mask_artist(raw) = @artist_masks.fetch(raw, raw)

        # Builds raw start/end date bounds for a single eligible chapter.
        #
        # @param chapter [Archive::Chapter] Candidate chapter.
        # @param collection [Archive::Collection] Archive collection.
        # @param chapter_map [Archive::ChapterMap] Chapter map.
        #
        # @return [Hash, nil]
        def raw_window(chapter, collection, chapter_map)
          return nil if chapter.number < @min_chapter

          nums = chapter_map.numbers_for(chapter.number).select { |num| collection.include?(num) }
          return nil if nums.empty?

          dates = nums.map { |num| collection.fetch(num).date.to_date }
          { chapter:, start_date: dates.min, end_date: dates.max }
        end

        # Converts raw chapter bounds into closed {Window} value objects.
        #
        # @param raw [Array<Hash>] Sorted raw chapter bounds.
        #
        # @return [Array<Window>]
        def finalize_windows(raw)
          raw.each_with_index.map do |item, index|
            next_start = raw[index + 1]&.dig(:start_date)
            window_end = next_start ? next_start - 1 : Date.new(2099, 12, 31)
            Window.new(chapter: item[:chapter], start_date: item[:start_date], end_date: item[:end_date], window_end:)
          end
        end
      end
    end
  end
end
