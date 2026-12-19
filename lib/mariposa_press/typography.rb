# frozen_string_literal: true

module Rubyists
  module MariposaPress
    # Typographic normalization and AsciiDoc escaping helpers for generated appendices.
    module Typography
      # Pattern matching characters requiring passthrough escaping in index titles.
      TITLE_ESCAPE = /(#|\]|::|_{2,})/

      # Pattern matching hash or double-underscore sequences in summaries with multiple hashes.
      MULTI_HASH = /(#|_{2,})/

      # Pattern matching double-underscore sequences in summaries.
      UNDERSCORES = /_{2,}/

      # Inline AsciiDoc delimiter tokens mapped to numeric HTML entities.
      INLINE_ESCAPES = {
        ']' => '&#93;',
        '[' => '&#91;',
        '#' => '&#35;',
        '::' => '&#58;&#58;',
        '__' => '&#95;&#95;',
        '**' => '&#42;&#42;',
        '++' => '&#43;&#43;',
        '^' => '&#94;',
        '~' => '&#126;',
        '{' => '&#123;',
        '}' => '&#125;',
        '_' => '&#95;',
        '*' => '&#42;',
        '`' => '&#96;',
      }.freeze

      # Compiled union pattern for inline AsciiDoc escaping.
      INLINE_ESCAPE_RE = Regexp.union(INLINE_ESCAPES.keys)

      # Leading characters that would trigger AsciiDoc block syntax in definition descriptions.
      LEADING_ESCAPES = {
        '.' => '&#46;',
        '=' => '&#61;',
        '/' => '&#47;',
        '+' => '&#43;',
        '-' => '&#45;',
      }.freeze

      # Pattern matching ordered-list markers at the start of a definition description.
      ORDERED_LIST_RE = /\A([A-Za-z]|\d+|[IVXivx]+)\.(\s)/

      module_function

      # Normalizes whitespace, em dashes, apostrophes, and paired quotation marks.
      #
      # @param raw [#to_s] Raw input string.
      #
      # @return [String]
      def normalize(raw)
        curl_quotes(squish(raw).gsub('--', '—').tr("'", '’'))
      end

      # Strips outer whitespace and collapses internal runs to single spaces.
      #
      # @param raw [#to_s] Raw input string.
      #
      # @return [String]
      def squish(raw) = raw.to_s.strip.gsub(/\s+/, ' ')

      # Alternates straight double quotes into typographic opening and closing quotes.
      #
      # @param text [String] Input text.
      #
      # @return [String]
      def curl_quotes(text)
        quotes = %w[“ ”].cycle
        text.gsub('"') { quotes.next }
      end

      # Escapes AsciiDoc macro/role syntax characters inside index titles.
      #
      # @param text [String] Title text.
      #
      # @return [String]
      def escape_title(text)
        text.gsub(TITLE_ESCAPE) { |tok| tok == ']' ? 'pass:[\]]' : "pass:[#{tok}]" }
      end

      # Escapes AsciiDoc inline syntax characters inside archive summaries.
      #
      # @param text [String] Summary text.
      #
      # @return [String]
      def escape_summary(text)
        pattern = text.count('#') >= 2 ? MULTI_HASH : UNDERSCORES
        text.gsub(pattern) { |tok| "pass:[#{tok}]" }
      end

      # Escapes inline AsciiDoc formatting characters using numeric character entities.
      #
      # @param text [#to_s] Inline text.
      #
      # @return [String]
      def escape_inline(text) = squish(text).gsub(INLINE_ESCAPE_RE, INLINE_ESCAPES)

      # Escapes text destined for a definition-list description line.
      #
      # @param text [#to_s] Definition description text.
      #
      # @return [String]
      def escape_dd(text)
        escaped = escape_inline(text)
        escaped = escape_leading_char(escaped)
        escaped.sub(ORDERED_LIST_RE, '\1&#46;\2')
      end

      # Escapes a leading character that could start an AsciiDoc block or heading.
      #
      # @param text [String] Already inline-escaped text.
      #
      # @return [String]
      def escape_leading_char(text)
        replacement = LEADING_ESCAPES[text[0]]
        replacement ? "#{replacement}#{text[1..]}" : text
      end
    end
  end
end
