# frozen_string_literal: true

require 'cgi/escape'
require_relative '../spotify/url'
require_relative 'models'

module Rubyists
  module MariposaPress
    module Soundtrack
      # Extracts `[.song]` liner-note cards from manuscript chapters and enriches them with share data.
      class CardExtractor
        # Pattern matching `[.song]` AsciiDoc open blocks.
        SONG_BLOCK_RE = /^\[[^\]]*\bsong\b[^\]]*\]\r?\n--\r?\n(.*?)\r?\n--/m

        # Pattern matching a linked title line (`https://...[_Title_] +`).
        SONG_LINK_RE = %r{\A(https?://\S+?)\[(.*)\]\s*\+?\z}

        # Initializes an extractor with share indices and artist display masks.
        #
        # @param shares [Array<Share>] Parsed Spotify shares.
        # @param windows [Array<Window>] Chronological chapter windows.
        # @param artist_masks [Hash{String => String}] Artist mask overrides.
        def initialize(shares:, windows:, artist_masks: {})
          @windows = windows
          @window_by_ch = windows.to_h { |win| [win.chapter.number, win] }
          @by_url = shares.group_by(&:url)
          @by_key = shares.group_by { |share| Soundtrack.song_key(share.title, share.artist) }
          @artist_masks = artist_masks
        end

        # Extracts all enriched {Card} records across `chapters`.
        #
        # @param chapters [Array<Archive::Chapter>] Manuscript chapters.
        #
        # @return [Array<Card>]
        def extract(chapters)
          chapters.flat_map { |chapter| extract_chapter(chapter) }
        end

        private

        # Extracts `[.song]` cards from a single chapter file.
        #
        # @param chapter [Archive::Chapter] Manuscript chapter.
        #
        # @return [Array<Card>]
        def extract_chapter(chapter)
          text = chapter.path.read(encoding: 'UTF-8')
          text.scan(SONG_BLOCK_RE).filter_map { |(inner)| parse_card(inner, chapter) }
        end

        # Parses a single `[.song]` block body into an enriched {Card}.
        #
        # @param inner [String] Inner AsciiDoc block content.
        # @param chapter [Archive::Chapter] Owning chapter.
        #
        # @return [Card, nil]
        def parse_card(inner, chapter)
          lines = inner.lines.map(&:strip).reject(&:empty?)
          return nil if lines.empty?

          url, title = parse_title_line(lines[0])
          artist_raw = CGI.unescapeHTML(lines[1].to_s)
          enrich_card(chapter:, url:, title:, artist_raw:)
        end

        # Parses `[url, title]` from the first line of a `[.song]` block.
        #
        # @param first [String] First non-empty line inside a `[.song]` block.
        #
        # @return [Array(String, String), Array(nil, String)]
        def parse_title_line(first)
          match = first.match(SONG_LINK_RE)
          return [Spotify::Url.normalize(match[1]) || match[1], clean_title(match[2])] if match

          [nil, clean_title(first.sub(/\s*\+\z/, ''))]
        end

        # Unescapes HTML entities and strips surrounding AsciiDoc italics underscores.
        #
        # @param raw [String] Raw title fragment.
        #
        # @return [String]
        def clean_title(raw) = CGI.unescapeHTML(raw.strip.sub(/\A_(.+)_\z/, '\1'))

        # Enriches parsed card fields with matched share date, senders, share count, and chapters.
        #
        # @param chapter [Archive::Chapter] Owning chapter.
        # @param url [String, nil] Canonical Spotify URL.
        # @param title [String] Track title.
        # @param artist_raw [String] Raw artist string.
        #
        # @return [Card]
        def enrich_card(chapter:, url:, title:, artist_raw:)
          url_hits = @by_url[url] || []
          key_hits = @by_key[Soundtrack.song_key(title, artist_raw)] || []
          all_hits = (url_hits + key_hits).uniq
          matched = match_share(url_hits.any? ? url_hits : key_hits, @window_by_ch[chapter.number])
          build_card(chapter, { url:, title:, artist: @artist_masks.fetch(artist_raw, artist_raw) }, all_hits, matched,
            [url_hits.size, key_hits.size, 1].max)
        end

        # Builds the immutable {Card} record from enriched match data.
        #
        # @param chapter [Archive::Chapter] Owning chapter.
        # @param base [Hash{Symbol => Object}] Core `{ url:, title:, artist: }` fields.
        # @param all_hits [Array<Share>] All matching shares.
        # @param matched [Share, nil] Primary matched share for this chapter.
        # @param share_count [Integer] Effective share count.
        #
        # @return [Card]
        def build_card(chapter, base, all_hits, matched, share_count)
          senders = all_hits.sort_by(&:date).map(&:sender).uniq
          sender = senders.any? ? senders.join(' & ') : matched&.sender
          chapters_shared = shared_chapters(all_hits, matched, chapter)
          Card.new(chapter:, **base, date: matched&.date, sender:, share_count:, chapters_shared:)
        end

        # Picks the share matching `window`, or falls back to the share closest to `window.start_date`.
        #
        # @param candidates [Array<Share>] Candidate shares.
        # @param window [Window, nil] Chapter date window.
        #
        # @return [Share, nil]
        def match_share(candidates, window)
          return candidates.first if candidates.empty? || window.nil?

          in_win = candidates.select { |share| share.date.between?(window.start_date, window.window_end) }
          in_win.first || candidates.min_by { |share| (share.date - window.start_date).abs }
        end

        # Computes sorted unique chapter numbers where a track was shared.
        #
        # @param all_hits [Array<Share>] Matching shares.
        # @param matched [Share, nil] Primary matched share.
        # @param chapter [Archive::Chapter] Current chapter.
        #
        # @return [Array<Integer>]
        def shared_chapters(all_hits, matched, chapter)
          nums = @windows.empty? ? [] : all_hits.map { |hit| hit_chapter_number(hit, matched, chapter) }
          (nums + [chapter.number]).uniq.sort
        end

        # Resolves the chapter number attributed to a matched share hit.
        #
        # @param hit [Share] Matching share.
        # @param matched [Share, nil] Primary matched share.
        # @param chapter [Archive::Chapter] Current chapter.
        #
        # @return [Integer]
        def hit_chapter_number(hit, matched, chapter)
          hit == matched ? chapter.number : Soundtrack.chapter_number_for(hit.date, @windows)
        end
      end
    end
  end
end
