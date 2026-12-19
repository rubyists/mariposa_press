# frozen_string_literal: true

require_relative 'spotify/cache'
require_relative 'spotify/entity_fetcher'
require_relative 'spotify/http_client'
require_relative 'spotify/metadata_parser'
require_relative 'spotify/url'

module Rubyists
  module MariposaPress
    # Batch-resolves Spotify URLs from a share log into a local JSON metadata cache.
    class SpotifyResolver
      # Number of concurrent worker threads for batch metadata fetching.
      THREADS = 6

      # Cache flush interval during batch resolution.
      FLUSH_EVERY = 50

      # Canonicalizes a Spotify URL via {Spotify::Url.normalize}.
      #
      # @param url [#to_s] Raw Spotify URL.
      #
      # @return [String, nil]
      def self.normalize_url(url) = Spotify::Url.normalize(url)

      # Parses Spotify embed `__NEXT_DATA__` via {Spotify::MetadataParser.parse_embed_next_data}.
      #
      # @param html [String] Embed HTML source.
      # @param type [String] Entity type.
      #
      # @return [Array]
      def self.parse_embed_next_data(html, type) = Spotify::MetadataParser.parse_embed_next_data(html, type)

      # Constructs a {SpotifyResolver} from a project's `mariposa.yml` settings.
      #
      # @param config [Config] Book configuration.
      # @param source [String, Pathname, nil] Optional share log override.
      # @param cache [String, Pathname, nil] Optional cache path override.
      # @param io [IO] Output stream.
      #
      # @return [SpotifyResolver]
      def self.for_project(config:, source: nil, cache: nil, io: $stdout)
        sc = config.soundtrack || {}
        src = source ? Pathname(source).expand_path : config.resolve_path(sc.fetch('source', 'build/data/spotify.txt'))
        cch = cache ? Pathname(cache).expand_path : config.resolve_path(sc.fetch('cache', 'build/data/spotify-resolved.json'))
        new(source: src, cache: cch, io:)
      end

      # Initializes a batch resolver composing cache and entity-fetcher collaborators.
      #
      # @param source [Pathname, String] Share log path.
      # @param cache [Pathname, String] Cache JSON path.
      # @param fetcher [Spotify::EntityFetcher, nil] Optional single-URL fetcher.
      # @param io [IO] Output stream.
      def initialize(source:, cache:, fetcher: nil, io: $stdout)
        @source = Pathname(source)
        @cache = Spotify::Cache.new(cache)
        @fetcher = fetcher || Spotify::EntityFetcher.new(io:)
        @io = io
      end

      # Extracts unique canonical Spotify URLs from the configured share log.
      #
      # @return [Array<String>]
      def extract_urls = Spotify::Url.extract_from_file(@source)

      # Resolves all uncached Spotify URLs or probes the first URL without writing cache.
      #
      # @param probe [Boolean] When `true`, inspects the first URL without modifying the cache.
      #
      # @return [void]
      def run(probe: false)
        urls = extract_urls
        return probe_first(urls) if probe

        resolve_batch(urls)
      end

      # Resolves metadata for a single Spotify URL.
      #
      # @param url [String] Spotify URL.
      # @param probe [Boolean] Whether to print probe diagnostics.
      #
      # @return [Hash]
      def resolve_one(url, probe: false) = @fetcher.call(url, probe:)

      private

      # Probes the first URL in `urls`.
      #
      # @param urls [Array<String>] Extracted URLs.
      #
      # @return [void]
      def probe_first(urls)
        raise 'No Spotify URLs found in source file.' if urls.empty?

        resolve_one(urls.first, probe: true)
      end

      # Resolves all pending URLs concurrently and prints a summary.
      #
      # @param urls [Array<String>] Extracted URLs.
      #
      # @return [void]
      def resolve_batch(urls)
        cache_data = @cache.load
        pending = urls.reject { |url| @cache.resolved?(cache_data[url]) }
        @io.puts "Total unique URLs: #{urls.size} (#{urls.size - pending.size} cached, #{pending.size} to fetch)"
        return if pending.empty?

        run_workers(pending, cache_data)
        report_batch(urls, cache_data)
      end

      # Runs worker threads over `pending`, saves the cache, and re-raises CAPTCHA errors.
      #
      # @param pending [Array<String>] Uncached URLs.
      # @param cache_data [Hash] Mutable cache hash.
      #
      # @return [void]
      def run_workers(pending, cache_data)
        state = { queue: build_queue(pending), mutex: Mutex.new, done: 0, total: pending.size, captcha: nil }
        Array.new([THREADS, pending.size].min) { Thread.new { worker_loop(state, cache_data) } }.each(&:join)
        @cache.save(cache_data)
        raise state[:captcha] if state[:captcha]
      end

      # Builds a pre-populated `Queue` from `items`.
      #
      # @param items [Array<String>] Items to enqueue.
      #
      # @return [Queue]
      def build_queue(items) = Queue.new.tap { |queue| items.each { |item| queue << item } }

      # Consumes queue entries until exhausted or halted by a CAPTCHA error.
      #
      # @param state [Hash] Shared worker state.
      # @param cache_data [Hash] Mutable cache hash.
      #
      # @return [void]
      def worker_loop(state, cache_data)
        while !state[:captcha] && (url = pop_next(state[:queue]))
          record_entry(state, cache_data, url, resolve_one(url))
        end
      rescue StandardError => e
        handle_worker_error(state, cache_data, url, e)
      end

      # Pops the next URL non-blockingly or returns `nil` when empty.
      #
      # @param queue [Queue] Work queue.
      #
      # @return [String, nil]
      def pop_next(queue)
        queue.pop(true)
      rescue ThreadError
        nil
      end

      # Stores a resolved entry under mutex and flushes periodically.
      #
      # @param state [Hash] Shared worker state.
      # @param cache_data [Hash] Mutable cache hash.
      # @param url [String] Source URL.
      # @param entry [Hash] Resolved cache entry.
      #
      # @return [void]
      def record_entry(state, cache_data, url, entry)
        state[:mutex].synchronize do
          cache_data[url] = entry
          cache_data[entry['url']] = entry if entry['url'] && entry['url'] != url
          state[:done] += 1
          flush_progress(state, cache_data)
        end
      end

      # Flushes cache to disk and logs progress at interval boundaries.
      #
      # @param state [Hash] Shared worker state.
      # @param cache_data [Hash] Mutable cache hash.
      #
      # @return [void]
      def flush_progress(state, cache_data)
        return unless (state[:done] % FLUSH_EVERY).zero? || state[:done] == state[:total]

        @cache.save(cache_data)
        @io.puts "Progress: #{state[:done]}/#{state[:total]}"
      end

      # Records worker exceptions, aborting batch resolution on CAPTCHA blocks.
      #
      # @param state [Hash] Shared worker state.
      # @param cache_data [Hash] Mutable cache hash.
      # @param url [String, nil] Failing URL.
      # @param error [StandardError] Raised exception.
      #
      # @return [void]
      def handle_worker_error(state, cache_data, url, error)
        state[:mutex].synchronize do
          return state[:captcha] ||= error if error.message.include?('CAPTCHA')

          cache_data[url] = { 'url' => url, 'status' => "error: #{error.class}: #{error.message}" } if url
          state[:done] += 1
        end
      end

      # Prints batch resolution counts and any unresolved URLs.
      #
      # @param urls [Array<String>] Extracted URLs.
      # @param cache_data [Hash] Final cache hash.
      #
      # @return [void]
      def report_batch(urls, cache_data)
        ok = urls.count { |url| @cache.resolved?(cache_data[url]) }
        partial = urls.count { |url| @cache.partial?(cache_data[url]) }
        failed = urls.size - ok - partial
        @io.puts "Done. Resolved: #{ok}/#{urls.size}, title-only: #{partial}, failed: #{failed}"
        report_unresolved(urls, cache_data) if partial.positive? || failed.positive?
      end

      # Prints cache entries that remain unresolved or partial.
      #
      # @param urls [Array<String>] Extracted URLs.
      # @param cache_data [Hash] Final cache hash.
      #
      # @return [void]
      def report_unresolved(urls, cache_data)
        @io.puts 'Unresolved or partial URLs:'
        urls.each { |url| @io.puts "  #{url} => #{cache_data[url].inspect}" unless @cache.resolved?(cache_data[url]) }
      end
    end
  end
end
