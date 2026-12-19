# frozen_string_literal: true

require 'pathname'
require 'yaml'

module MariposaPress
  # Optional book-level configuration loaded from mariposa.yml in the book root.
  class Config
    FILENAME = 'mariposa.yml'

    def self.load(root)
      root_path = Pathname(root).expand_path
      file = root_path / FILENAME
      raw = file.file? ? (YAML.safe_load_file(file) || {}) : {}
      new(root_path, raw)
    end

    attr_reader :root, :raw

    def initialize(root, raw = {})
      @root = Pathname(root).expand_path
      @raw = raw || {}
    end

    def words_target
      val = @raw['words_target']
      val ? Integer(val) : nil
    end

    def pages
      Array(@raw['pages']).filter_map do |entry|
        next unless entry.is_a?(Hash) && entry['source'] && entry['output']

        {
          source: resolve_path(entry['source']),
          output: entry['output'].to_s
        }
      end
    end

    def archive
      @raw['archive'].is_a?(Hash) ? @raw['archive'] : nil
    end

    def archive?
      !archive.nil?
    end

    def archive_posts_dir
      resolve_path(archive&.fetch('posts_dir', nil))
    end

    def archive_static_dir
      resolve_path(archive&.fetch('static_dir', nil))
    end

    def archive_chapter_map
      resolve_path(archive&.fetch('chapter_map', 'manuscript/chapters.yml'))
    end

    def archive_index_output
      resolve_path(archive&.fetch('index_output', 'manuscript/index.adoc'))
    end

    def archive_draft_index_output
      resolve_path(archive&.fetch('draft_index_output', 'build/index.adoc'))
    end

    def archive_goal
      val = archive&.fetch('goal', nil)
      val ? Integer(val) : nil
    end

    def soundtrack
      @raw['soundtrack'].is_a?(Hash) ? @raw['soundtrack'] : nil
    end

    def soundtrack?
      !soundtrack.nil?
    end

    def cloudflare
      @raw['cloudflare'].is_a?(Hash) ? @raw['cloudflare'] : {}
    end

    def resolve_path(rel_or_abs)
      return nil if rel_or_abs.nil? || rel_or_abs.to_s.empty?

      p = Pathname(rel_or_abs.to_s)
      p.absolute? ? p : (@root / p).cleanpath
    end
  end
end
