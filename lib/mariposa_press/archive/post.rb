# frozen_string_literal: true

require 'date'
require 'yaml'
require_relative '../typography'

module Rubyists
  module MariposaPress
    module Archive
      # Value object representing a published AsciiDoc post with YAML front matter.
      Post = Data.define(:number, :date, :filename, :title, :summary, :cover) do
        # Pattern extracting leading YAML front matter fenced by `---`.
        const_set(:FRONT_MATTER, /\A---\r?\n(.*?)\r?\n---/m) unless const_defined?(:FRONT_MATTER)

        # Parses a published post file or returns `nil` for drafts or undated files.
        #
        # @param path [Pathname] AsciiDoc post path.
        #
        # @return [Post, nil]
        def self.parse(path)
          meta = read_meta(path)
          from_meta(meta, path) if publishable?(meta)
        end

        # Builds an unnumbered {Post} from parsed front matter metadata.
        #
        # @param meta [Hash] Parsed YAML front matter.
        # @param path [Pathname] Source file path.
        #
        # @return [Post]
        def self.from_meta(meta, path)
          new(
            number: nil,
            date: parse_date(meta['date']),
            filename: path.basename.to_s,
            title: Typography.normalize(meta['title']),
            summary: Typography.normalize(meta['summary']),
            cover: meta['cover'].to_s.strip,
          )
        end

        # Reads and parses YAML front matter from a file.
        #
        # @param path [Pathname] Source file path.
        #
        # @return [Hash]
        def self.read_meta(path)
          yaml = path.read(encoding: 'UTF-8')[self::FRONT_MATTER, 1]
          yaml ? (YAML.safe_load(yaml, permitted_classes: [Date, Time]) || {}) : {}
        end

        # Reports whether front matter represents a published, titled, dated post.
        #
        # @param meta [Hash] Parsed front matter.
        #
        # @return [Boolean]
        def self.publishable?(meta)
          meta['draft'] != true && !meta['date'].nil? && !meta['title'].to_s.empty?
        end

        # Coerces a front matter date value into a `DateTime`.
        #
        # @param raw [DateTime, Time, Date, String] Raw date field.
        #
        # @return [DateTime]
        def self.parse_date(raw)
          case raw
          when DateTime then raw
          when Time then raw.to_datetime
          when Date then DateTime.new(raw.year, raw.month, raw.day)
          else DateTime.parse(raw.to_s.strip.gsub(/\A['"]+|['"]+\z/, ''))
          end
        end

        # @param num [Integer] Sequential publication number.
        # @return [Post] Copy with `number` assigned.
        def numbered(num) = with(number: num)

        # @return [Array] Chronological sort key `[date, filename]`.
        def sort_key = [date, filename]

        # @return [String] Human-readable date such as `Dec 19, 2026`.
        def formatted_date = date.strftime('%b %-d, %Y')

        # @return [String] AsciiDoc-safe title.
        def safe_title = Typography.escape_title(title)

        # @return [String] AsciiDoc-safe summary or an em dash when blank.
        def safe_summary = summary.empty? ? '—' : Typography.escape_summary(summary)

        # Resolves the post's cover image path under `static_dir`.
        #
        # @param static_dir [Pathname, nil] Static directory root.
        #
        # @return [Pathname, nil]
        def cover_path(static_dir) = cover.empty? || static_dir.nil? ? nil : static_dir / cover

        # Renders the AsciiDoc definition-list entry lines for this post.
        #
        # @param photograph [Boolean] Whether to append the `(photograph)` tag.
        #
        # @return [Array<String>]
        def to_index_entry(photograph: false)
          tag = photograph ? ' [.rtag]#(photograph)#' : ''
          header = format(
            '[.rnum]#%<num>03d# [.rtitle]#%<title>s# [.rsep]#·# [.rdate]#%<date>s#%<tag>s::',
            num: number, title: safe_title, date: formatted_date, tag:,
          )
          [header, safe_summary, '']
        end
      end
    end
  end
end
