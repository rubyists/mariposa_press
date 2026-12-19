# frozen_string_literal: true

require 'json'

module Rubyists
  module MariposaPress
    module Spotify
      # Manages atomic JSON persistence and completeness checks for resolved Spotify metadata.
      class Cache
        # Initializes a cache backed by `path`.
        #
        # @param path [Pathname, String] Cache JSON file path.
        def initialize(path)
          @path = Pathname(path)
        end

        # Loads the cached JSON hash from disk, or returns an empty hash when absent.
        #
        # @return [Hash{String => Hash}]
        def load
          @path.file? ? JSON.parse(@path.read(encoding: 'UTF-8')) : {}
        end

        # Atomically writes `data` sorted by key to disk as formatted JSON.
        #
        # @param data [Hash{String => Hash}] Cache data hash.
        #
        # @return [void]
        def save(data)
          @path.dirname.mkpath
          tmp = Pathname("#{@path}.tmp")
          tmp.write("#{JSON.pretty_generate(data.sort.to_h)}\n", encoding: 'UTF-8')
          tmp.rename(@path)
        end

        # Reports whether a cache entry is complete (HTTP 200 with title, plus artist for tracks).
        #
        # @param entry [Hash, nil] Cached entry hash.
        #
        # @return [Boolean]
        def resolved?(entry)
          return false unless entry.is_a?(Hash) && entry['status'] == 200 && !entry['title'].to_s.empty?

          entry['type'] == 'track' ? !entry['artist'].to_s.empty? : true
        end

        # Reports whether a cache entry has a title but is still missing required metadata.
        #
        # @param entry [Hash, nil] Cached entry hash.
        #
        # @return [Boolean]
        def partial?(entry)
          entry.is_a?(Hash) && entry['status'] == 200 && !entry['title'].to_s.empty? && !resolved?(entry)
        end
      end
    end
  end
end
