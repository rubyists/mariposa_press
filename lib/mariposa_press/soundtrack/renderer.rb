# frozen_string_literal: true

require_relative '../typography'

module Rubyists
  module MariposaPress
    module Soundtrack
      # Renders curated manuscript soundtrack appendices and full share archives to AsciiDoc.
      class Renderer
        # Initializes a renderer with configuration options from `mariposa.yml`.
        #
        # @param opts [Hash] Soundtrack configuration options.
        def initialize(opts = {})
          @opts = opts || {}
        end

        # Renders the full chronological soundtrack share archive document.
        #
        # @param grouped [Array<Array(Archive::Chapter, Array<Share>)>] Chapter-grouped shares.
        # @param total [Integer] Total share count.
        # @param unique [Integer] Unique URL count.
        #
        # @return [String]
        def render_archive(grouped, total:, unique:)
          lines = archive_header(total:, unique:)
          seq = 0
          grouped.each do |chapter, items|
            lines.concat(archive_section(chapter, items) { seq += 1 })
          end
          "#{lines.join("\n").rstrip}\n"
        end

        # Renders the curated `[#soundtrack.appendix.soundtrack]` manuscript appendix.
        #
        # @param grouped [Hash{Archive::Chapter => Array<Card>}] Chapter-grouped cards.
        # @param shares_count [Integer] Total share count from log (0 when unavailable).
        # @param keep_draft [Boolean] Whether to preserve a leading `// draft: true` line.
        #
        # @return [String]
        def render_curated(grouped, shares_count:, keep_draft:)
          lines = curated_header(keep_draft:)
          grouped.each { |chapter, items| lines.concat(curated_section(chapter, items)) }
          lines.concat(curated_footer(shares_count))
          "#{lines.join("\n").rstrip}\n"
        end

        private

        # Builds the archive document header lines.
        #
        # @param total [Integer] Total share count.
        # @param unique [Integer] Unique URL count.
        #
        # @return [Array<String>]
        def archive_header(total:, unique:)
          title = @opts.fetch('archive_title', 'Soundtrack Archive')
          intro_tpl = @opts.fetch('archive_intro', 'Every shared track (%<unique>d unique links across %<total>d shares).')
          lines = ["= #{title}", '', format(intro_tpl, unique:, total:)]
          note = @opts['archive_note']
          lines << note unless note.to_s.empty?
          lines << ''
        end

        # Builds archive lines for a single chapter section.
        #
        # @param chapter [Archive::Chapter, nil] Owning chapter.
        # @param items [Array<Share>] Shares in this chapter.
        # @yield Yields to obtain the next 1-based sequence number.
        #
        # @return [Array<String>]
        def archive_section(chapter, items)
          heading = chapter ? "== Chapter #{chapter.number} · #{chapter.title}" : '== Shares'
          [heading, ''] + items.flat_map { |share| archive_entry(share, yield) }
        end

        # Builds the definition-list lines for a single archive share.
        #
        # @param share [Share] Share record.
        # @param num [Integer] Sequential share number.
        #
        # @return [Array<String>]
        def archive_entry(share, num)
          tpl = '%<num>03d · %<url>s[%<title>s] · %<date>s (%<sender>s)::'
          title = Typography.escape_inline(share.title)
          date = share.date.strftime('%b %-d, %Y')
          [format(tpl, num:, url: share.url, title:, date:, sender: share.sender), artist_line(share.artist, share.type), '']
        end

        # Builds the curated soundtrack appendix header lines.
        #
        # @param keep_draft [Boolean] Whether to prepend `// draft: true`.
        #
        # @return [Array<String>]
        def curated_header(keep_draft:)
          prefix = keep_draft ? ['// draft: true'] : []
          heading = @opts.fetch('curated_heading', 'The Songs')
          intro = @opts.fetch('curated_intro', 'Songs woven through the chapters.')
          prefix + ['// Auto-generated from chapter [.song] cards by mariposa_press soundtrack.',
            '[#soundtrack.appendix.soundtrack]', "== #{heading}", '', '[.index-note]', intro, '']
        end

        # Builds curated lines for a single chapter's song cards.
        #
        # @param chapter [Archive::Chapter] Owning chapter.
        # @param items [Array<Card>] Chapter song cards.
        #
        # @return [Array<String>]
        def curated_section(chapter, items)
          [chapter.heading, '', '[.rambling-index]'] + items.flat_map { |card| curated_entry(card) }
        end

        # Builds the definition-list lines for a single curated song card.
        #
        # @param card [Card] Enriched song card.
        #
        # @return [Array<String>]
        def curated_entry(card)
          title_str = Typography.escape_inline(card.title)
          title_part = card.url ? "#{card.url}[[.rtitle]##{title_str}#]" : "[.rtitle]##{title_str}#"
          meta = card_meta(card)
          suffix = meta.empty? ? '' : " #{meta.join(' ')}"
          ["#{title_part}#{suffix}::", artist_line(card.artist, 'track'), '']
        end

        # Builds date and attribution tag tokens for a curated card.
        #
        # @param card [Card] Enriched song card.
        #
        # @return [Array<String>]
        def card_meta(card)
          meta = []
          meta << "[.rsep]#·# [.rdate]##{card.date.strftime('%b %-d, %Y')}#" if card.date
          tags = card_tags(card)
          meta << "[.rtag]#(#{tags.join(' · ')})#" if tags.any?
          meta
        end

        # Builds parenthetical sender, repeat-count, and chapter-list tags for a curated card.
        #
        # @param card [Card] Enriched song card.
        #
        # @return [Array<String>]
        def card_tags(card)
          [
            card.sender,
            ("#{card.share_count}×" if card.share_count > 1),
            ("Ch. #{card.chapters_shared.join(', ')}" if card.chapters_shared.size > 1),
          ].compact
        end

        # Builds the optional curated appendix footer lines linking to the full archive.
        #
        # @param shares_count [Integer] Share count loaded from log.
        #
        # @return [Array<String>]
        def curated_footer(shares_count)
          tpl = @opts['curated_footer']
          return [] if tpl.to_s.empty?

          fallback = @opts['fallback_total'] ? Integer(@opts['fallback_total']) : 0
          total = shares_count.positive? ? shares_count : fallback
          ['[.index-note]', format(tpl, total:, link: @opts.fetch('archive_link', 'songs.html'))]
        end

        # Formats the description line for an artist or entity-type fallback.
        #
        # @param artist [String] Artist string.
        # @param type [String] Entity type (`track`, `album`, `playlist`, `artist`).
        #
        # @return [String]
        def artist_line(artist, type)
          return Typography.escape_dd(artist) unless artist.to_s.empty?

          %w[album playlist artist].include?(type) ? "(#{type})" : '—'
        end
      end
    end
  end
end
