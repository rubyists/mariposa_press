# frozen_string_literal: true

require 'set'
require_relative 'digest_index'
require_relative 'post'

module MariposaPress
  module Archive
    # Ordered collection of published archive posts and their cover image digests.
    class Collection
      include Enumerable

      def self.load(posts_dir:, static_dir: nil, goal: nil)
        new(read_posts(posts_dir), static_dir, goal: goal)
      end

      def self.read_posts(posts_dir)
        return [] unless posts_dir&.directory?

        posts_dir.glob('*.adoc')
                 .filter_map { |path| Post.parse(path) }
                 .sort_by(&:sort_key)
                 .map.with_index(1) { |post, num| post.numbered(num) }
      end

      attr_reader :covers, :goal

      def initialize(posts, static_dir = nil, goal: nil)
        @by_number = posts.to_h { |p| [p.number, p] }
        @covers = build_cover_index(posts, static_dir)
        @goal = goal
      end

      def each(&)          = @by_number.each_value(&)
      def fetch(number)    = @by_number.fetch(number)
      def include?(number) = @by_number.key?(number)
      def numbers          = @by_number.keys.to_set
      def size             = @by_number.size
      def remaining        = goal ? [goal - size, 0].max : 0

      private

      def build_cover_index(posts, static_dir)
        posts.each_with_object(DigestIndex.new) do |post, index|
          path = post.cover_path(static_dir)
          index.record(path, post.number) if path
        end
      end
    end
  end
end
