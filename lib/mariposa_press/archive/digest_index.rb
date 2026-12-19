# frozen_string_literal: true

require 'digest'

module MariposaPress
  module Archive
    # Maps SHA-256 image digests to the published post numbers that use them.
    class DigestIndex
      def self.digest(path) = Digest::SHA256.file(path.to_s).hexdigest

      def initialize(by_digest = Hash.new { |h, k| h[k] = [] })
        @by_digest = by_digest
      end

      def record(path, number)
        @by_digest[self.class.digest(path)] << number if path&.file?
      end

      def numbers_for(path)
        return [] unless path&.file?

        @by_digest.fetch(self.class.digest(path), [])
      end
    end
  end
end
