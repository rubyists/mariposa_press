# frozen_string_literal: true

require 'yaml'

module Rubyists
  module MariposaPress
    # Optional book-level configuration loaded from `mariposa.yml` in the book root.
    class Config
      # Default configuration filename inside a book root.
      FILENAME = 'mariposa.yml'

      # Loads `mariposa.yml` from `root` if present, otherwise returns an empty configuration.
      #
      # @param root [String, Pathname] Book root directory.
      #
      # @return [Config]
      def self.load(root)
        root_path = Pathname(root).expand_path
        file = root_path / FILENAME
        raw = file.file? ? (YAML.safe_load_file(file) || {}) : {}
        new(root_path, raw)
      end

      # @return [Pathname] Expanded book root directory.
      attr_reader :root

      # @return [Hash] Raw parsed YAML configuration hash.
      attr_reader :raw

      # Initializes a configuration object for a book root.
      #
      # @param root [String, Pathname] Book root directory.
      # @param raw [Hash, nil] Parsed YAML hash.
      def initialize(root, raw = {})
        @root = Pathname(root).expand_path
        @raw = raw || {}
      end

      # @return [Integer, nil] Optional target manuscript word count.
      def words_target = int_opt(@raw, 'words_target')

      # Returns configured companion pages to compile into the book output directory.
      #
      # @return [Array<Hash{Symbol => Object}>]
      def pages
        Array(@raw['pages']).filter_map { |entry| build_page_entry(entry) }
      end

      # @return [Hash, nil] Archive configuration section.
      def archive = hash_section('archive')

      # @return [Boolean] Whether archive indexing/auditing is configured.
      def archive? = !archive.nil?

      # @return [Pathname, nil] Directory of published archive posts.
      def archive_posts_dir = path_opt(archive, 'posts_dir')

      # @return [Pathname, nil] Static asset directory containing post cover images.
      def archive_static_dir = path_opt(archive, 'static_dir')

      # @return [Pathname, nil] Chapter-to-post mapping YAML file.
      def archive_chapter_map = path_opt(archive, 'chapter_map', 'manuscript/chapters.yml')

      # @return [Pathname, nil] Published archive index AsciiDoc output path.
      def archive_index_output = path_opt(archive, 'index_output', 'manuscript/index.adoc')

      # @return [Pathname, nil] Draft archive index AsciiDoc output path.
      def archive_draft_index_output = path_opt(archive, 'draft_index_output', 'build/index.adoc')

      # @return [Integer, nil] Optional target total post count for the archive.
      def archive_goal = int_opt(archive, 'goal')

      # @return [Hash, nil] Soundtrack configuration section.
      def soundtrack = hash_section('soundtrack')

      # @return [Boolean] Whether soundtrack generation is configured.
      def soundtrack? = !soundtrack.nil?

      # @return [Hash] Cloudflare Access configuration section.
      def cloudflare = hash_section('cloudflare') || {}

      # Resolves a relative path against {#root}, returning absolute paths unchanged.
      #
      # @param rel_or_abs [String, Pathname, nil] Relative or absolute path.
      #
      # @return [Pathname, nil]
      def resolve_path(rel_or_abs)
        return nil if rel_or_abs.nil? || rel_or_abs.to_s.empty?

        path = Pathname(rel_or_abs.to_s)
        path.absolute? ? path : (@root / path).cleanpath
      end

      private

      # Returns a top-level section hash or `nil` when absent or non-hash.
      #
      # @param key [String] Section key.
      #
      # @return [Hash, nil]
      def hash_section(key) = @raw[key].is_a?(Hash) ? @raw[key] : nil

      # Parses an optional integer value from a configuration hash.
      #
      # @param hash [Hash, nil] Source hash.
      # @param key [String] Lookup key.
      #
      # @return [Integer, nil]
      def int_opt(hash, key)
        val = hash&.fetch(key, nil)
        val ? Integer(val) : nil
      end

      # Resolves an optional path value from a configuration hash.
      #
      # @param hash [Hash, nil] Source hash.
      # @param key [String] Lookup key.
      # @param default [String, nil] Fallback relative path.
      #
      # @return [Pathname, nil]
      def path_opt(hash, key, default = nil) = resolve_path(hash&.fetch(key, default))

      # Converts a raw page configuration entry into `{ source:, output: }`.
      #
      # @param entry [Object] Raw page entry.
      #
      # @return [Hash{Symbol => Object}, nil]
      def build_page_entry(entry)
        return nil unless entry.is_a?(Hash) && entry['source'] && entry['output']

        { source: resolve_path(entry['source']), output: entry['output'].to_s }
      end
    end
  end
end
