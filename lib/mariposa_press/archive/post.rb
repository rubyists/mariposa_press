# frozen_string_literal: true

require 'date'
require 'yaml'
require_relative '../typography'

module MariposaPress
  module Archive
    # Value object representing a published AsciiDoc post with YAML front matter.
    class Post < Data.define(:number, :date, :filename, :title, :summary, :cover)
      FRONT_MATTER = /\A---\r?\n(.*?)\r?\n---/m

      def self.parse(path)
        meta = read_meta(path)
        from_meta(meta, path) if publishable?(meta)
      end

      def self.from_meta(meta, path)
        new(
          number: nil,
          date: parse_date(meta['date']),
          filename: path.basename.to_s,
          title: Typography.normalize(meta['title']),
          summary: Typography.normalize(meta['summary']),
          cover: meta['cover'].to_s.strip
        )
      end

      def self.read_meta(path)
        yaml = path.read(encoding: 'UTF-8')[FRONT_MATTER, 1]
        yaml ? (YAML.safe_load(yaml, permitted_classes: [Date, Time]) || {}) : {}
      end

      def self.publishable?(meta)
        meta['draft'] != true && meta['date'] && !meta['title'].to_s.empty?
      end

      def self.parse_date(raw)
        case raw
        when DateTime then raw
        when Time     then raw.to_datetime
        when Date     then DateTime.new(raw.year, raw.month, raw.day)
        else DateTime.parse(raw.to_s.strip.gsub(/\A['"]+|['"]+\z/, ''))
        end
      end

      def numbered(num)          = with(number: num)
      def sort_key               = [date, filename]
      def formatted_date         = date.strftime('%b %-d, %Y')
      def safe_title             = Typography.escape_title(title)
      def safe_summary           = summary.empty? ? '—' : Typography.escape_summary(summary)
      def cover_path(static_dir) = cover.empty? || static_dir.nil? ? nil : static_dir / cover

      def to_index_entry(photograph: false)
        tag = photograph ? ' [.rtag]#(photograph)#' : ''
        header = format('[.rnum]#%<num>03d# [.rtitle]#%<title>s# [.rsep]#·# [.rdate]#%<date>s#%<tag>s::',
                        num: number, title: safe_title, date: formatted_date, tag: tag)
        [header, safe_summary, '']
      end
    end
  end
end
