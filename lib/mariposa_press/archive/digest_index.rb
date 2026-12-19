# frozen_string_literal: true

require 'digest'

module Rubyists
  module MariposaPress
    # Archive indexing, chapter mapping, and manuscript synchronization auditing.
    module Archive
      # Maps SHA-256 image digests to the published post numbers that use them.
      class DigestIndex
        # Computes the hex SHA-256 digest for a file on disk.
        #
        # @param path [Pathname, String] File path.
        #
        # @return [String]
        def self.digest(path) = Digest::SHA256.file(path.to_s).hexdigest

        # Initializes an index backed by a digest-to-numbers hash.
        #
        # @param by_digest [Hash{String => Array<Integer>}] Initial index hash.
        def initialize(by_digest = Hash.new { |hash, key| hash[key] = [] })
          @by_digest = by_digest
        end

        # Records `number` against the digest of `path` when the file exists.
        #
        # @param path [Pathname, nil] Image file path.
        # @param number [Integer] Archive item number.
        #
        # @return [void]
        def record(path, number)
          @by_digest[self.class.digest(path)] << number if path&.file?
        end

        # Returns all archive item numbers matching the digest of `path`.
        #
        # @param path [Pathname, nil] Image file path.
        #
        # @return [Array<Integer>]
        def numbers_for(path)
          return [] unless path&.file?

          @by_digest.fetch(self.class.digest(path), [])
        end
      end
    end
  end
end
