# frozen_string_literal: true

require 'asciidoctor'
require 'cgi'

module MariposaPress
  # Plain-text Asciidoctor backend preserving verbatim monospace indentation,
  # bracketing inline photo descriptions as [Photo: ...], and stripping ZWSPs.
  class TextConverter < Asciidoctor::Converter::Base
    register_for 'mariposa-text'

    alias convert_embedded content_only
    alias convert_example content_only
    alias convert_thematic_break skip

    def convert_open(node)
      return format_song(node) if node.role?('song')

      node.content
    end

    def convert_section(node)
      prefix = case node.id
               when /\Achapter-(\d+)\z/ then "Chapter #{Regexp.last_match(1)}. "
               when 'epilogue' then 'Epilogue. '
               end
      "#{prefix}#{node.title}\n\n#{node.content}"
    end

    def convert_paragraph(node)
      return format_song(node) if node.role?('song')

      "#{node.content}\n"
    end
    def convert_listing(node) = "#{node.content}\n"

    def convert_inline_quoted(node)
      node.type == :monospaced ? "`#{node.text}`" : node.text
    end

    def convert_inline_anchor(node) = node.text || node.target
    def convert_inline_break(node) = "#{node.text}\n"

    def convert_image(node)
      return '' if node.role?('cover-art')

      parts = [node.attr('alt'), node.title].compact.reject(&:empty?)
      return '' if parts.empty?

      "[Photo: #{parts.join(' — ')}]\n"
    end

    def convert_dlist(node)
      node.items.map do |terms, definition|
        [*terms.map(&:text), definition&.text].compact.join("\n") + "\n"
      end.join("\n")
    end

    def self.export_file(source, output_path)
      logger = Asciidoctor::MemoryLogger.new
      previous = Asciidoctor::LoggerManager.logger
      Asciidoctor::LoggerManager.logger = logger
      text = Asciidoctor.convert_file(
        source.to_s,
        safe: :safe,
        backend: 'mariposa-text',
        to_file: false,
        header_footer: false,
        attributes: %w[plain-text figure-caption!]
      )
      warn_or_error = logger.messages.select { |m| %i[WARN ERROR FATAL].include?(m[:severity]) }
      raise "AsciiDoc error exporting #{source}: #{warn_or_error.first[:message]}" unless warn_or_error.empty?

      cleaned = CGI.unescapeHTML(text).delete("\u200B").sub(/\A\n+/, '').rstrip + "\n"
      File.write(output_path.to_s, cleaned, encoding: 'UTF-8')
    ensure
      Asciidoctor::LoggerManager.logger = previous if previous
    end

    private

    def format_song(node) = "[♪ #{node.content.strip.gsub(/\s*\n\s*/, ' — ')}]\n"
  end
end
