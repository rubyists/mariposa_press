# frozen_string_literal: true

require 'json'
require_relative 'http_client'
require_relative 'metadata_parser'
require_relative 'url'

module Rubyists
  module MariposaPress
    module Spotify
      # Resolves a single Spotify URL via short-link expansion, embed JSON, OpenGraph, and oEmbed fallbacks.
      class EntityFetcher
        # Initializes an entity fetcher with an HTTP client and output stream.
        #
        # @param http [HttpClient] HTTP client collaborator.
        # @param io [IO] Output stream for probe diagnostics.
        def initialize(http: HttpClient.new, io: $stdout)
          @http = http
          @io = io
        end

        # Resolves metadata for `url` into a cacheable hash.
        #
        # @param url [String] Canonical or short Spotify URL.
        # @param probe [Boolean] Whether to print verbose diagnostic lines.
        #
        # @return [Hash]
        def call(url, probe: false)
          canonical = expand_short_url(url, probe:)
          return canonical if canonical.is_a?(Hash)

          type, id = Url.parse_type_id(canonical)
          return unrecognized_entry(canonical) unless type && id

          resolve_entity(url:, canonical:, type:, id:, probe:)
        end

        private

        # Follows `spotify.link` redirects to a canonical URL or returns an error entry.
        #
        # @param url [String] Raw URL.
        # @param probe [Boolean] Whether to raise on fetch error.
        #
        # @return [String, Hash]
        def expand_short_url(url, probe:)
          return url unless url.start_with?('https://spotify.link/')

          res, final_url = @http.fetch_with_retry(url)
          return fetch_error_entry(res, url:, probe:) if res.is_a?(Exception)

          Url.normalize(final_url) || url
        end

        # Resolves embed, OpenGraph, and oEmbed metadata for a parsed Spotify entity.
        #
        # @param url [String] Original URL.
        # @param canonical [String] Canonical URL.
        # @param type [String] Entity type.
        # @param id [String] Spotify entity ID.
        # @param probe [Boolean] Whether to print probe diagnostics.
        #
        # @return [Hash]
        def resolve_entity(url:, canonical:, type:, id:, probe:)
          embed = fetch_embed(type:, id:, canonical:, probe:)
          return embed[:error] if embed[:error]

          open_graph = needs_og?(embed, type) ? fetch_og(canonical, type, embed) : {}
          oembed = probe || embed[:title].to_s.empty? ? fetch_oembed_fallback(canonical, type, embed) : nil
          entry = build_entry(url:, canonical:, type:, embed:)
          log_probe(url:, canonical:, embed:, open_graph:, oembed:, entry:) if probe
          entry
        end

        # Fetches and parses the Spotify embed page for an entity.
        #
        # @param type [String] Entity type.
        # @param id [String] Entity ID.
        # @param canonical [String] Canonical URL.
        # @param probe [Boolean] Whether to raise on error.
        #
        # @return [Hash]
        def fetch_embed(type:, id:, canonical:, probe:)
          embed_url = Url.embed_url(type, id)
          res, = @http.fetch_with_retry(embed_url)
          return { error: fetch_error_entry(res, url: canonical, type:, probe:) } if res.is_a?(Exception)

          parse_embed_response(res, embed_url:, type:)
        end

        # Parses an embed response into title, artist, status, and raw entity fields.
        #
        # @param res [Net::HTTPResponse, nil] Embed HTTP response.
        # @param embed_url [String] Embed URL.
        # @param type [String] Entity type.
        #
        # @return [Hash]
        def parse_embed_response(res, embed_url:, type:)
          return { embed_url:, title: nil, artist: nil, status: nil, entity: nil } unless res

          body = res.body.to_s.force_encoding('UTF-8').scrub
          title, artist, entity = MetadataParser.parse_embed_next_data(body, type)
          @http.check_captcha!(body, MetadataParser.page_title(body), res.code, embed_url) if title.to_s.empty?
          { embed_url:, title:, artist:, status: res.code.to_i, entity: }
        end

        # Reports whether OpenGraph fallback is needed for missing title or artist.
        #
        # @param embed [Hash] Parsed embed metadata.
        # @param type [String] Entity type.
        #
        # @return [Boolean]
        def needs_og?(embed, type)
          embed[:title].to_s.empty? || (%w[track album].include?(type) && embed[:artist].to_s.empty?)
        end

        # Fetches the canonical page and applies OpenGraph metadata onto `embed`.
        #
        # @param canonical [String] Canonical URL.
        # @param type [String] Entity type.
        # @param embed [Hash] Mutable metadata hash.
        #
        # @return [Hash]
        def fetch_og(canonical, type, embed)
          res, = @http.fetch_with_retry(canonical)
          return {} unless res.is_a?(Net::HTTPResponse)

          embed[:status] = res.code.to_i if embed[:status].nil? || embed[:status] != 200
          apply_og(res, canonical:, type:, embed:)
        end

        # Extracts OpenGraph fields, checks for CAPTCHA gates, and fills missing fields.
        #
        # @param res [Net::HTTPResponse] Canonical page response.
        # @param canonical [String] Canonical URL.
        # @param type [String] Entity type.
        # @param embed [Hash] Mutable metadata hash.
        #
        # @return [Hash]
        def apply_og(res, canonical:, type:, embed:)
          body = res.body.to_s.force_encoding('UTF-8').scrub
          open_graph = MetadataParser.parse_open_graph(body)
          verify_og_captcha!(body, open_graph, res.code, canonical, embed)
          merge_og_fields(embed, open_graph, type)
          open_graph
        end

        # Checks for CAPTCHA pages when neither embed nor OpenGraph yielded a title.
        #
        # @param body [String] Response body.
        # @param open_graph [Hash] Parsed OpenGraph fields.
        # @param code [String] HTTP status code.
        # @param canonical [String] Canonical URL.
        # @param embed [Hash] Current embed fields.
        #
        # @return [void]
        def verify_og_captcha!(body, open_graph, code, canonical, embed)
          return unless open_graph[:og_title].to_s.empty? && embed[:title].to_s.empty?

          @http.check_captcha!(body, open_graph[:html_title], code, canonical)
        end

        # Fills blank title and artist slots from parsed OpenGraph fields.
        #
        # @param embed [Hash] Mutable metadata hash.
        # @param open_graph [Hash] Parsed OpenGraph fields.
        # @param type [String] Entity type.
        #
        # @return [void]
        def merge_og_fields(embed, open_graph, type)
          embed[:title] = open_graph[:og_title] if embed[:title].to_s.empty? && !open_graph[:og_title].to_s.empty?
          embed[:artist] = MetadataParser.parse_artist(type:, open_graph:) if embed[:artist].to_s.empty?
        end

        # Fetches oEmbed JSON and fills remaining blank title or artist fields.
        #
        # @param canonical [String] Canonical URL.
        # @param type [String] Entity type.
        # @param embed [Hash] Mutable metadata hash.
        #
        # @return [Hash, nil]
        def fetch_oembed_fallback(canonical, type, embed)
          oembed = @http.fetch_oembed(canonical)
          return nil unless oembed

          embed[:title] = oembed['title'] if embed[:title].to_s.empty?
          embed[:artist] = oembed['author_name'] if embed[:artist].to_s.empty? && oembed['author_name'] && type != 'artist'
          oembed
        end

        # Assembles the normalized cache entry hash for a resolved entity.
        #
        # @param url [String] Original URL.
        # @param canonical [String] Canonical URL.
        # @param type [String] Entity type.
        # @param embed [Hash] Resolved fields.
        #
        # @return [Hash]
        def build_entry(url:, canonical:, type:, embed:)
          entry = { 'type' => type, 'url' => canonical, 'title' => embed[:title] }
            .merge('artist' => embed[:artist], 'status' => embed[:status] || 200)
          entry['source_url'] = url if canonical != url
          entry
        end

        # Builds an error cache entry or raises during probe mode.
        #
        # @param error [Exception] Fetch exception.
        # @param url [String] Failing URL.
        # @param probe [Boolean] Whether probe mode is active.
        # @param type [String, nil] Optional entity type.
        #
        # @return [Hash]
        def fetch_error_entry(error, url:, probe:, type: nil)
          raise "Probe failed: #{error.class}: #{error.message}" if probe

          entry = { 'url' => url, 'status' => "error: #{error.class}: #{error.message}" }
          type ? entry.merge('type' => type) : entry
        end

        # Builds an error entry for an unrecognized Spotify URL.
        #
        # @param canonical [String] Unrecognized URL.
        #
        # @return [Hash]
        def unrecognized_entry(canonical)
          { 'type' => 'unknown', 'url' => canonical, 'title' => nil, 'artist' => nil, 'status' => 'error: unrecognized url' }
        end

        # Prints probe diagnostic output to `@io`.
        #
        # @param url [String] Original URL.
        # @param canonical [String] Canonical URL.
        # @param embed [Hash] Embed lookup hash.
        # @param open_graph [Hash] OpenGraph debug hash.
        # @param oembed [Hash, nil] oEmbed JSON payload.
        # @param entry [Hash] Final cache entry.
        #
        # @return [void]
        def log_probe(url:, canonical:, embed:, open_graph:, oembed:, entry:) # rubocop:disable Metrics/ParameterLists
          entity = embed[:entity]
          @io.puts "URL: #{url}\nCanonical: #{canonical}\nEmbed URL: #{embed[:embed_url]} (HTTP #{embed[:status]})"
          @io.puts "Embed entity keys: #{entity.is_a?(Hash) ? entity.keys.inspect : entity.class}"
          @io.puts "OG fallback: #{open_graph.inspect}" unless open_graph.empty?
          @io.puts "oEmbed title: #{oembed&.dig('title').inspect}\nParsed entry: #{JSON.pretty_generate(entry)}"
        end
      end
    end
  end
end
