# frozen_string_literal: true

module Rubyists
  module MariposaPress
    # Spotify link normalization, HTTP fetching, metadata parsing, and local caching.
    module Spotify
      # Extracts and canonicalizes Spotify URLs from share logs.
      module Url
        # Pattern matching Spotify share links inside raw chat logs.
        URL_RE = %r{https?://(?:open\.spotify\.com|spotify\.link)/\S+}

        # Pattern matching canonical or locale/embed Spotify entity URLs.
        OPEN_RE = %r{\Ahttps?://open\.spotify\.com/(?:intl-[a-z0-9-]+/)?(?:embed/)?(track|album|playlist|artist)/([A-Za-z0-9]+)}

        # Pattern matching Spotify Wrapped share URLs containing a `track-id` parameter.
        WRAPPED_RE = %r{\Ahttps?://open\.spotify\.com/wrapped/share/}

        # Pattern matching `track-id` query parameters on Wrapped URLs.
        TRACK_ID_RE = /[?&]track-id=([A-Za-z0-9]+)/

        # Pattern matching Spotify short links.
        SHORT_RE = %r{\Ahttps?://spotify\.link/([A-Za-z0-9]+)}

        # Pattern matching trailing punctuation attached to URLs in prose logs.
        TRAILING_PUNCT_RE = /[.,)\]>'"]+$/

        module_function

        # Canonicalizes a Spotify URL, returning `nil` for unsupported or session links.
        #
        # @param url [#to_s] Raw Spotify URL.
        #
        # @return [String, nil]
        def normalize(url)
          raw = url.to_s
          return nil if raw.include?('/socialsession/')

          normalize_open(raw) || normalize_wrapped(raw) || normalize_short(raw)
        end

        # Extracts unique canonical Spotify URLs from a text share log file.
        #
        # @param path [Pathname] Share log path.
        #
        # @return [Array<String>]
        def extract_from_file(path)
          raise "Spotify share log not found: #{path}" unless path.file?

          urls = []
          File.foreach(path, encoding: 'UTF-8', chomp: true) { |line| urls.concat(extract_from_line(line)) }
          urls.uniq
        end

        # Extracts canonical Spotify URLs from a single text line.
        #
        # @param line [String] Log line text.
        #
        # @return [Array<String>]
        def extract_from_line(line)
          line.scan(URL_RE).filter_map { |raw| normalize(raw.sub(TRAILING_PUNCT_RE, '')) }
        end

        # Extracts `[type, id]` from a canonical `open.spotify.com` URL.
        #
        # @param url [String] Canonical Spotify URL.
        #
        # @return [Array<String>, nil]
        def parse_type_id(url)
          url.match(%r{open\.spotify\.com/(track|album|playlist|artist)/([A-Za-z0-9]+)})&.captures
        end

        # Builds the Spotify embed URL for a given entity type and ID.
        #
        # @param type [String] Entity type (`track`, `album`, `playlist`, `artist`).
        # @param id [String] Spotify base62 identifier.
        #
        # @return [String]
        def embed_url(type, id) = "https://open.spotify.com/embed/#{type}/#{id}"

        # Canonicalizes a standard `open.spotify.com` URL.
        #
        # @param raw [String] Raw URL.
        #
        # @return [String, nil]
        def normalize_open(raw)
          match = raw.match(OPEN_RE)
          "https://open.spotify.com/#{match[1]}/#{match[2]}" if match
        end

        # Canonicalizes a Spotify Wrapped share URL.
        #
        # @param raw [String] Raw URL.
        #
        # @return [String, nil]
        def normalize_wrapped(raw)
          return nil unless raw.match?(WRAPPED_RE)

          match = raw.match(TRACK_ID_RE)
          "https://open.spotify.com/track/#{match[1]}" if match
        end

        # Canonicalizes a `spotify.link` short URL.
        #
        # @param raw [String] Raw URL.
        #
        # @return [String, nil]
        def normalize_short(raw)
          match = raw.match(SHORT_RE)
          "https://spotify.link/#{match[1]}" if match
        end
      end
    end
  end
end
