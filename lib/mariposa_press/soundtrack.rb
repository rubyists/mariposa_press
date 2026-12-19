# frozen_string_literal: true

require 'cgi'
require 'date'
require 'fileutils'
require 'json'
require 'pathname'
require_relative 'archive/book'
require_relative 'archive/chapter_map'
require_relative 'archive/collection'
require_relative 'draft'
require_relative 'spotify_resolver'
require_relative 'typography'

module MariposaPress
  # Generates:
  #   1. Curated manuscript soundtrack appendix (manuscript/soundtrack.adoc) from chapter [.song] cards
  #   2. Full share archive (reference/soundtrack-archive.adoc) from a share log + resolved Spotify cache
  class SoundtrackGenerator
    LINE_RE       = %r{\A(\d+)/(\d+)/(\d+),\s*(\d+:\d+)\s*-\s*([^:]+):\s*(.*)\z}
    URL_RE        = %r{https?://(?:open\.spotify\.com|spotify\.link)/\S+}
    SONG_BLOCK_RE = /^\[[^\]]*\bsong\b[^\]]*\]\r?\n--\r?\n(.*?)\r?\n--/m
    SONG_LINK_RE  = %r{\A(https?://\S+?)\[(.*)\]\s*\+?\z}

    Share = Data.define(:date, :sender, :url, :type, :title, :artist)
    Card  = Data.define(:chapter, :url, :title, :artist, :date, :sender, :share_count, :chapters_shared)

    def initialize(paths:, config:, io: $stdout)
      @paths = paths
      @config = config
      @io = io
      @opts = config.soundtrack || {}
      @source = config.resolve_path(@opts.fetch('source', 'build/data/spotify.txt'))
      @cache_path = config.resolve_path(@opts.fetch('cache', 'build/data/spotify-resolved.json'))
      @soundtrack_out = config.resolve_path(@opts.fetch('output', 'manuscript/soundtrack.adoc'))
      @archive_out = config.resolve_path(@opts.fetch('archive_output', 'reference/soundtrack-archive.adoc'))
      @senders = (@opts['senders'] || {}).transform_keys(&:to_s).transform_values(&:to_s)
      @artist_masks = (@opts['artist_masks'] || {}).transform_keys(&:to_s).transform_values(&:to_s)
      @min_chapter = Integer(@opts.fetch('min_chapter', 1))
    end

    def run
      chapters = load_chapters
      windows = build_chapter_windows(chapters)
      shares = load_shares
      write_archive(shares, windows) if shares.any? && @archive_out
      write_curated(chapters, windows, shares)
    end

    private

    def load_chapters
      @collection = if @config.archive?
                      Archive::Collection.load(
                        posts_dir: @config.archive_posts_dir,
                        static_dir: @config.archive_static_dir,
                        goal: @config.archive_goal
                      )
                    end
      @chapter_map = @config.archive? ? Archive::ChapterMap.load(@config.archive_chapter_map) : nil
      book = Archive::Book.load(paths: @paths, covers: @collection&.covers)
      book.chapters(include_drafts: true)
    end

    def build_chapter_windows(chapters)
      return [] unless @collection && @chapter_map

      list = chapters.filter_map do |ch|
        next if ch.number < @min_chapter

        nums = @chapter_map.numbers_for(ch.number).select { |n| @collection.include?(n) }
        next if nums.empty?

        dates = nums.map { |n| @collection.fetch(n).date.to_date }
        { chapter: ch, start_date: dates.min, end_date: dates.max }
      end.sort_by { |w| [w[:start_date], w[:chapter].number] }

      list.each_with_index do |w, idx|
        next_start = list[idx + 1]&.dig(:start_date)
        w[:window_end] = next_start ? next_start - 1 : Date.new(2099, 12, 31)
      end
      list
    end

    def load_shares
      return [] unless @source&.file? && @cache_path&.file?

      cache = JSON.parse(@cache_path.read(encoding: 'UTF-8'))
      shares = []
      current_date = nil
      current_sender = nil

      File.foreach(@source, encoding: 'UTF-8', chomp: true) do |line|
        body = line
        if (m = line.match(LINE_RE))
          month, day, year = m[1].to_i, m[2].to_i, 2000 + m[3].to_i
          current_date = Date.new(year, month, day)
          raw_sender = m[5].strip
          current_sender = @senders.fetch(raw_sender, raw_sender)
          body = m[6]
        end
        next unless current_date

        body.scan(URL_RE) do |raw|
          cleaned = raw.sub(/[.,)\]>'"]+$/, '')
          norm = SpotifyResolver.normalize_url(cleaned)
          next unless norm

          meta = cache[norm] || {}
          canonical = meta['url'] || norm
          meta = cache[canonical] || meta
          type = meta['type'] || canonical[%r{open\.spotify\.com/(track|album|playlist|artist)/}, 1] || 'track'
          title = meta['title'].to_s.strip
          artist = mask_artist(meta['artist'].to_s.strip)
          title = canonical.split('/').last if title.empty?

          shares << Share.new(
            date: current_date,
            sender: current_sender,
            url: canonical,
            type: type,
            title: title,
            artist: artist
          )
        end
      end

      shares
    end

    def mask_artist(raw)
      @artist_masks.fetch(raw, raw)
    end

    def write_archive(shares, windows)
      grouped = group_by_chapter(shares, windows)
      unique_count = shares.map(&:url).uniq.size
      archive_title = @opts.fetch('archive_title', 'Soundtrack Archive')
      intro_tpl = @opts.fetch('archive_intro', 'Every shared track (%<unique>d unique links across %<total>d shares).')
      intro = format(intro_tpl, unique: unique_count, total: shares.size)
      note = @opts['archive_note']

      lines = ["= #{archive_title}", '', intro]
      lines << note if note && !note.empty?
      lines << ''

      seq = 0
      grouped.each do |chapter, items|
        lines << (chapter ? "== Chapter #{chapter.number} · #{chapter.title}" : '== Shares')
        lines << ''
        items.each do |share|
          seq += 1
          date_str = share.date.strftime('%b %-d, %Y')
          title_str = Typography.escape_inline(share.title)
          lines << format(
            '%<num>03d · %<url>s[%<title>s] · %<date>s (%<sender>s)::',
            num: seq,
            url: share.url,
            title: title_str,
            date: date_str,
            sender: share.sender
          )
          lines << artist_line(share.artist, share.type)
          lines << ''
        end
      end

      FileUtils.mkdir_p(@archive_out.dirname)
      @archive_out.write("#{lines.join("\n").rstrip}\n", encoding: 'UTF-8')
      @io.puts "archive:    #{@archive_out} (#{shares.size} shares, #{unique_count} unique links across #{grouped.size} chapters)"
    end

    def write_curated(chapters, windows, shares)
      by_url = shares.group_by(&:url)
      by_key = shares.group_by { |s| song_key(s.title, s.artist) }
      window_by_ch = windows.to_h { |w| [w[:chapter].number, w] }

      cards = chapters.flat_map do |ch|
        extract_chapter_cards(ch, window_by_ch[ch.number], windows, by_url, by_key)
      end

      grouped = cards.group_by(&:chapter)
      keep_draft = @soundtrack_out.file? && Draft.draft?(@soundtrack_out)
      heading = @opts.fetch('curated_heading', 'The Songs')
      intro = @opts.fetch('curated_intro', 'Songs woven through the chapters.')

      lines = []
      lines << '// draft: true' if keep_draft
      lines.concat([
        '// Auto-generated from chapter [.song] cards by mariposa_press soundtrack.',
        '[#soundtrack.appendix.soundtrack]',
        "== #{heading}",
        '',
        '[.index-note]',
        intro,
        ''
      ])

      grouped.each do |chapter, items|
        lines << chapter.heading
        lines << ''
        lines << '[.rambling-index]'
        items.each do |card|
          title_str = Typography.escape_inline(card.title)
          title_part = card.url ? "#{card.url}[[.rtitle]##{title_str}#]" : "[.rtitle]##{title_str}#"
          meta = []
          meta << "[.rsep]#·# [.rdate]##{card.date.strftime('%b %-d, %Y')}#" if card.date
          tag_parts = []
          tag_parts << card.sender if card.sender
          tag_parts << "#{card.share_count}×" if card.share_count > 1
          tag_parts << "Ch. #{card.chapters_shared.join(', ')}" if card.chapters_shared.size > 1
          meta << "[.rtag]#(#{tag_parts.join(' · ')})#" if tag_parts.any?
          suffix = meta.empty? ? '' : " #{meta.join(' ')}"
          lines << "#{title_part}#{suffix}::"
          lines << artist_line(card.artist, 'track')
          lines << ''
        end
      end

      footer_tpl = @opts['curated_footer']
      if footer_tpl && !footer_tpl.empty?
        fallback_total = @opts['fallback_total'] ? Integer(@opts['fallback_total']) : 0
        archive_total = shares.any? ? shares.size : fallback_total
        archive_link = @opts.fetch('archive_link', 'songs.html')
        lines << '[.index-note]'
        lines << format(footer_tpl, total: archive_total, link: archive_link)
      end

      FileUtils.mkdir_p(@soundtrack_out.dirname)
      @soundtrack_out.write("#{lines.join("\n").rstrip}\n", encoding: 'UTF-8')
      @io.puts "soundtrack: #{@soundtrack_out} (#{cards.size} curated songs across #{grouped.size} chapters)"
    end

    def extract_chapter_cards(chapter, window, windows, by_url, by_key)
      text = chapter.path.read(encoding: 'UTF-8')
      text.scan(SONG_BLOCK_RE).filter_map do |(inner)|
        block_lines = inner.lines.map(&:strip).reject(&:empty?)
        next if block_lines.empty?

        first = block_lines[0]
        artist_raw = CGI.unescapeHTML(block_lines[1].to_s)
        if (m = first.match(SONG_LINK_RE))
          url = SpotifyResolver.normalize_url(m[1]) || m[1]
          title_raw = CGI.unescapeHTML(m[2].strip.sub(/\A_(.+)_\z/, '\1'))
        else
          url = nil
          title_raw = CGI.unescapeHTML(first.sub(/\s*\+\z/, '').strip.sub(/\A_(.+)_\z/, '\1'))
        end

        url_matches = by_url[url] || []
        key_matches = by_key[song_key(title_raw, artist_raw)] || []
        all_matches = (url_matches + key_matches).uniq
        ordered = all_matches.sort_by(&:date)
        senders = ordered.map(&:sender).uniq
        candidates = url_matches.any? ? url_matches : key_matches
        matched = match_share(candidates, window)
        sender_label = senders.any? ? senders.join(' & ') : matched&.sender
        count = [url_matches.size, key_matches.size, 1].max
        chapters_shared = if windows.any?
                            all_matches.map { |s| s == matched ? chapter.number : chapter_num_for(s.date, windows) }.uniq
                          else
                            []
                          end
        chapters_shared << chapter.number unless chapters_shared.include?(chapter.number)
        chapters_shared.sort!
        Card.new(
          chapter: chapter,
          url: url,
          title: title_raw,
          artist: mask_artist(artist_raw),
          date: matched&.date,
          sender: sender_label,
          share_count: count,
          chapters_shared: chapters_shared
        )
      end
    end

    def chapter_num_for(date, windows)
      win = windows.rindex { |w| w[:start_date] <= date }
      (win ? windows[win][:chapter] : windows.first[:chapter]).number
    end

    def song_key(title, artist)
      [title.to_s.downcase.gsub(/[^a-z0-9]+/, ''), artist.to_s.downcase.gsub(/[^a-z0-9]+/, '')]
    end

    def match_share(candidates, window)
      return nil if candidates.nil? || candidates.empty?
      return candidates.first unless window

      in_window = candidates.select { |s| s.date >= window[:start_date] && s.date <= window[:window_end] }
      return in_window.first if in_window.any?

      candidates.min_by { |s| (s.date - window[:start_date]).abs }
    end

    def group_by_chapter(shares, windows)
      return [[nil, shares]] if windows.empty?

      grouped = Hash.new { |h, k| h[k] = [] }
      shares.each do |share|
        win = windows.rindex { |w| w[:start_date] <= share.date }
        target = win ? windows[win][:chapter] : windows.first[:chapter]
        grouped[target] << share
      end
      grouped.sort_by { |ch, _| ch.number }
    end

    def artist_line(artist, type)
      return Typography.escape_dd(artist) unless artist.to_s.empty?

      case type
      when 'album'    then '(album)'
      when 'playlist' then '(playlist)'
      when 'artist'   then '(artist)'
      else '—'
      end
    end
  end
end
