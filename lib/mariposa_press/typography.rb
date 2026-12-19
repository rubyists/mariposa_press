# frozen_string_literal: true

module MariposaPress
  # Typographic normalization and AsciiDoc escaping helpers for generated appendices.
  module Typography
    TITLE_ESCAPE = /(#|\]|::|_{2,})/
    MULTI_HASH   = /(#|_{2,})/
    UNDERSCORES  = /_{2,}/

    module_function

    def normalize(raw)
      curl_quotes(squish(raw).gsub('--', '—').gsub("'", '’'))
    end

    def squish(raw)
      raw.to_s.strip.gsub(/\s+/, ' ')
    end

    def curl_quotes(text)
      quotes = %w[“ ”].cycle
      text.gsub('"') { quotes.next }
    end

    def escape_title(text)
      text.gsub(TITLE_ESCAPE) { |tok| tok == ']' ? 'pass:[\]]' : "pass:[#{tok}]" }
    end

    def escape_summary(text)
      pattern = text.count('#') >= 2 ? MULTI_HASH : UNDERSCORES
      text.gsub(pattern) { |tok| "pass:[#{tok}]" }
    end

    def escape_inline(text)
      text.to_s.strip.gsub(/\s+/, ' ')
          .gsub(']', '&#93;')
          .gsub('[', '&#91;')
          .gsub('#', '&#35;')
          .gsub('::', '&#58;&#58;')
          .gsub('__', '&#95;&#95;')
          .gsub('**', '&#42;&#42;')
          .gsub('++', '&#43;&#43;')
          .gsub('^', '&#94;')
          .gsub('~', '&#126;')
          .gsub('{', '&#123;')
          .gsub('}', '&#125;')
          .gsub('_', '&#95;')
          .gsub('*', '&#42;')
          .gsub('`', '&#96;')
    end

    def escape_dd(text)
      s = escape_inline(text)
      s = "&#46;#{s[1..]}" if s.start_with?('.')
      s = "&#61;#{s[1..]}" if s.start_with?('=')
      s = "&#47;#{s[1..]}" if s.start_with?('/')
      s = "&#43;#{s[1..]}" if s.start_with?('+')
      s = "&#45;#{s[1..]}" if s.start_with?('-')
      s.sub(/\A([A-Za-z]|\d+|[IVXivx]+)\.(\s)/, '\1&#46;\2')
    end
  end
end
