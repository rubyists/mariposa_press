# frozen_string_literal: true

require 'cgi/escape'
require 'json'

module Rubyists
  module MariposaPress
    module Spotify
      # Parses title and artist metadata from Spotify embed `__NEXT_DATA__`, OpenGraph tags, and HTML titles.
      module MetadataParser
        # Pattern extracting the embedded Next.js JSON payload from Spotify embed pages.
        NEXT_DATA_RE = %r{<script[^>]+id=["']__NEXT_DATA__["'][^>]*>(.*?)</script>}m

        # Pattern extracting the HTML `<title>` element text.
        HTML_TITLE_RE = %r{<title[^>]*>(.*?)</title>}im

        # Pattern matching Spotify HTML `<title>` artist attribution format.
        TITLE_ARTIST_RE = /\A.+?\s+-\s+(?:song(?: and lyrics)?|single|album|ep|playlist)\s+by\s+(.+?)\s*\|\s*Spotify\z/i

        # Generic entity type words ignored when parsing OpenGraph description segments.
        GENERIC_TYPES_RE = /\A(Song|Track|Album|Single|EP|Playlist|Artist|Podcast)\z/i

        module_function

        # Extracts `[title, artist, entity]` from a Spotify embed HTML page's `__NEXT_DATA__`.
        #
        # @param html [String] Embed HTML source.
        # @param type [String] Entity type (`track`, `album`, `playlist`, `artist`).
        #
        # @return [Array(String, String, Hash), Array(nil, nil, Object)]
        def parse_embed_next_data(html, type)
          match = html.match(NEXT_DATA_RE)
          return [nil, nil, nil] unless match

          json = JSON.parse(match[1])
          entity = json.dig('props', 'pageProps', 'state', 'data', 'entity')
          return [nil, nil, json] unless entity.is_a?(Hash)

          [entity['name'] || entity['title'], extract_embed_artist(entity, type), entity]
        rescue JSON::ParserError
          [nil, nil, nil]
        end

        # Extracts OpenGraph and HTML title fields from a canonical Spotify page.
        #
        # @param html [String] Page HTML source.
        #
        # @return [Hash{Symbol => String, nil}]
        def parse_open_graph(html)
          {
            html_title: page_title(html),
            og_title: meta_content(html, 'og:title'),
            og_desc: meta_content(html, 'og:description'),
            musician_desc: meta_content(html, 'music:musician_description'),
          }
        end

        # Extracts the `<meta>` tag content for a given property or name attribute.
        #
        # @param html [String] HTML source.
        # @param key [String] Meta property or name.
        #
        # @return [String, nil]
        def meta_content(html, key)
          escaped = Regexp.escape(key)
          pattern = meta_patterns(escaped).find { |re| html.match?(re) }
          pattern ? CGI.unescapeHTML(html.match(pattern)[1]).strip : nil
        end

        # Extracts and whitespace-normalizes the HTML `<title>` text.
        #
        # @param html [String] HTML source.
        #
        # @return [String, nil]
        def page_title(html)
          match = html.match(HTML_TITLE_RE)
          match ? CGI.unescapeHTML(match[1]).gsub(/\s+/, ' ').strip : nil
        end

        # Infers artist attribution from OpenGraph metadata and HTML title fallbacks.
        #
        # @param type [String] Entity type.
        # @param open_graph [Hash{Symbol => String, nil}] Output of {.parse_open_graph}.
        #
        # @return [String, nil]
        def parse_artist(type:, open_graph:)
          return nil if type == 'artist'
          return open_graph[:musician_desc] unless open_graph[:musician_desc].to_s.empty?

          artist_from_og_desc(type, open_graph[:og_desc]) || artist_from_html_title(open_graph[:html_title])
        end

        # Resolves artist names from a `__NEXT_DATA__` entity hash.
        #
        # @param entity [Hash] Parsed Spotify entity.
        # @param type [String] Entity type.
        #
        # @return [String, nil]
        def extract_embed_artist(entity, type)
          return nil if type == 'artist'

          artists = Array(entity['artists']).filter_map { |item| item['name'] if item.is_a?(Hash) }.uniq
          return artists.join(', ') if artists.any?

          subtitle = entity['subtitle'].to_s.strip
          subtitle.empty? ? nil : subtitle
        end

        # Returns attribute-order-tolerant `<meta>` regexes for `escaped_key`.
        #
        # @param escaped_key [String] Regex-escaped meta key.
        #
        # @return [Array<Regexp>]
        def meta_patterns(escaped_key)
          [
            /<meta[^>]+(?:property|name)=["']#{escaped_key}["'][^>]+content=["']([^"']*)["']/i,
            /<meta[^>]+content=["']([^"']*)["'][^>]+(?:property|name)=["']#{escaped_key}["']/i,
          ]
        end

        # Extracts an artist or curator name from Spotify's `og:description`.
        #
        # @param type [String] Entity type.
        # @param og_desc [String, nil] Raw `og:description`.
        #
        # @return [String, nil]
        def artist_from_og_desc(type, og_desc)
          cleaned = og_desc.to_s.sub(/\AListen to .*? on Spotify\.\s*/i, '').strip
          return nil if cleaned.empty?

          leading_artist_segment(cleaned) || playlist_curator(type, cleaned)
        end

        # Extracts a non-generic artist segment preceding the first middot separator.
        #
        # @param cleaned [String] Stripped OpenGraph description.
        #
        # @return [String, nil]
        def leading_artist_segment(cleaned)
          return nil unless cleaned.include?('·')

          first = cleaned.split(/\s*·\s*/).first.to_s.strip
          first unless first.empty? || first.match?(GENERIC_TYPES_RE)
        end

        # Extracts playlist curator attribution from a `Playlist · Name` description.
        #
        # @param type [String] Entity type.
        # @param cleaned [String] Stripped OpenGraph description.
        #
        # @return [String, nil]
        def playlist_curator(type, cleaned)
          cleaned[/\APlaylist\s*·\s*([^·]+)/i, 1]&.strip if type == 'playlist'
        end

        # Extracts an artist name from Spotify's `<title>` pattern.
        #
        # @param html_title [String, nil] Page title string.
        #
        # @return [String, nil]
        def artist_from_html_title(html_title)
          html_title.to_s[TITLE_ARTIST_RE, 1]&.strip
        end
      end
    end
  end
end
