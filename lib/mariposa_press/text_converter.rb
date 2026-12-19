# frozen_string_literal: true

require 'asciidoctor'
require 'cgi/escape'
require_relative 'asciidoctor_runner'

module Rubyists
  module MariposaPress
    # Plain-text Asciidoctor backend preserving verbatim monospace indentation,
    # bracketing inline photo descriptions as `[Photo: ...]`, formatting song cards,
    # and stripping zero-width spaces.
    class TextConverter < Asciidoctor::Converter::Base
      register_for 'mariposa-text'

      alias convert_embedded content_only
      alias convert_example content_only
      alias convert_thematic_break skip

      # Exports an AsciiDoc source file to a cleaned plain-text output file.
      #
      # @param source [Pathname, String] Source AsciiDoc path.
      # @param output_path [Pathname, String] Destination `.txt` path.
      #
      # @return [void]
      def self.export_file(source, output_path)
        text = AsciidoctorRunner.convert_file(
          source,
          backend: 'mariposa-text',
          header_footer: false,
          attributes: %w[plain-text figure-caption!],
        )
        cleaned = "#{CGI.unescapeHTML(text).delete("\u200B").sub(/\A\n+/, '').rstrip}\n"
        File.write(output_path.to_s, cleaned, encoding: 'UTF-8')
      end

      # Converts an open block, formatting `[.song]` liner-note cards specially.
      #
      # @param node [Asciidoctor::Block] Open block node.
      #
      # @return [String]
      def convert_open(node) = node.role?('song') ? format_song(node) : node.content

      # Converts a section heading and body with chapter/epilogue prefixes.
      #
      # @param node [Asciidoctor::Section] Section node.
      #
      # @return [String]
      def convert_section(node) = "#{section_prefix(node.id)}#{node.title}\n\n#{node.content}"

      # Converts a paragraph block, formatting `[.song]` cards specially.
      #
      # @param node [Asciidoctor::Block] Paragraph node.
      #
      # @return [String]
      def convert_paragraph(node) = node.role?('song') ? format_song(node) : "#{node.content}\n"

      # Converts a verbatim listing block, preserving indentation.
      #
      # @param node [Asciidoctor::Block] Listing node.
      #
      # @return [String]
      def convert_listing(node) = "#{node.content}\n"

      # Converts inline quoted text, wrapping monospaced spans in backticks.
      #
      # @param node [Asciidoctor::Inline] Inline quoted node.
      #
      # @return [String]
      def convert_inline_quoted(node) = node.type == :monospaced ? "`#{node.text}`" : node.text

      # Converts an inline anchor to its label or target URL.
      #
      # @param node [Asciidoctor::Inline] Inline anchor node.
      #
      # @return [String]
      def convert_inline_anchor(node) = node.text || node.target

      # Converts an inline hard line break.
      #
      # @param node [Asciidoctor::Inline] Inline break node.
      #
      # @return [String]
      def convert_inline_break(node) = "#{node.text}\n"

      # Converts an image block to `[Photo: alt — caption]`, omitting cover art.
      #
      # @param node [Asciidoctor::Block] Image node.
      #
      # @return [String]
      def convert_image(node)
        return '' if node.role?('cover-art')

        parts = [node.attr('alt'), node.title].compact.reject(&:empty?)
        parts.empty? ? '' : "[Photo: #{parts.join(' — ')}]\n"
      end

      # Converts a description list into plain-text term/definition stanzas.
      #
      # @param node [Asciidoctor::List] Description list node.
      #
      # @return [String]
      def convert_dlist(node)
        node.items.map { |terms, defn| "#{[*terms.map(&:text), defn&.text].compact.join("\n")}\n" }.join("\n")
      end

      private

      # Computes the plain-text prefix for a chapter or epilogue section ID.
      #
      # @param id [String, nil] Section ID.
      #
      # @return [String, nil]
      def section_prefix(id)
        return "Chapter #{Regexp.last_match(1)}. " if id =~ /\Achapter-(\d+)\z/

        'Epilogue. ' if id == 'epilogue'
      end

      # Formats a `[.song]` block as a single-line music note callout.
      #
      # @param node [Asciidoctor::Block] Song block node.
      #
      # @return [String]
      def format_song(node) = "[♪ #{node.content.strip.gsub(/\s*\n\s*/, ' — ')}]\n"
    end
  end
end
