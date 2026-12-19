# frozen_string_literal: true

require_relative 'digest_index'
require_relative 'post'

module Rubyists
  module MariposaPress
    module Archive
      # Ordered collection of published archive posts and their cover image digests.
      class Collection
        include Enumerable

        # Loads and numbers all published `.adoc` posts in `posts_dir`.
        #
        # @param posts_dir [Pathname, nil] Directory containing archive posts.
        # @param static_dir [Pathname, nil] Static directory for cover image matching.
        # @param goal [Integer, nil] Optional target total post count.
        #
        # @return [Collection]
        def self.load(posts_dir:, static_dir: nil, goal: nil)
          new(read_posts(posts_dir), static_dir, goal:)
        end

        # Reads, filters, sorts, and numbers published posts from `posts_dir`.
        #
        # @param posts_dir [Pathname, nil] Directory containing archive posts.
        #
        # @return [Array<Post>]
        def self.read_posts(posts_dir)
          return [] unless posts_dir&.directory?

          posts_dir.glob('*.adoc')
            .filter_map { |path| Post.parse(path) }
            .sort_by(&:sort_key)
            .map.with_index(1) { |post, num| post.numbered(num) }
        end

        # @return [DigestIndex] Cover image SHA-256 index.
        attr_reader :covers

        # @return [Integer, nil] Optional archive target total.
        attr_reader :goal

        # Initializes a collection from ordered numbered posts.
        #
        # @param posts [Array<Post>] Numbered posts.
        # @param static_dir [Pathname, nil] Static directory for cover image digests.
        # @param goal [Integer, nil] Optional archive target total.
        def initialize(posts, static_dir = nil, goal: nil)
          @by_number = posts.to_h { |post| [post.number, post] }
          @covers = build_cover_index(posts, static_dir)
          @goal = goal
        end

        # Iterates over posts in publication order.
        #
        # @yield [post] Each {Post} in the collection.
        # @return [Enumerator, Hash]
        def each(&) = @by_number.each_value(&)

        # @param number [Integer] Post number.
        # @return [Post]
        def fetch(number) = @by_number.fetch(number)

        # @param number [Integer] Post number.
        # @return [Boolean]
        def include?(number) = @by_number.key?(number)

        # @return [Set<Integer>] All published post numbers.
        def numbers = @by_number.keys.to_set

        # @return [Integer] Number of published posts.
        def size = @by_number.size

        # @return [Integer] Remaining posts until {#goal}, or `0`.
        def remaining = goal ? [goal - size, 0].max : 0

        private

        # Indexes cover image files by SHA-256 digest.
        #
        # @param posts [Array<Post>] Numbered posts.
        # @param static_dir [Pathname, nil] Static directory root.
        #
        # @return [DigestIndex]
        def build_cover_index(posts, static_dir)
          posts.each_with_object(DigestIndex.new) do |post, index|
            path = post.cover_path(static_dir)
            index.record(path, post.number) if path
          end
        end
      end
    end
  end
end
