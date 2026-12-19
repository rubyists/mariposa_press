# frozen_string_literal: true

require 'asciidoctor'
require 'cgi/escape'
require_relative 'draft'

module Rubyists
  module MariposaPress
    # Generates AsciiDoc front and back cover boards from `manuscript/book.adoc`
    # header attributes and optional `manuscript/back-cover.adoc` copy.
    class Covers
      # Loads cover metadata and optional back cover copy from a manuscript directory.
      #
      # @param manuscript [String, Pathname] Manuscript directory path.
      # @param include_drafts [Boolean] Whether to include a draft-marked back cover.
      #
      # @return [Covers]
      def self.load(manuscript, include_drafts: false)
        dir = Pathname(manuscript)
        header = Asciidoctor.load_file((dir / 'book.adoc').to_s, safe: :safe, parse_header_only: true)
        new(**header_attributes(header), back: read_back_copy(dir / 'back-cover.adoc', include_drafts:))
      end

      # Generates and writes `build/front-cover.adoc` and `build/back-cover.adoc`.
      #
      # @param paths [Paths] Book paths.
      # @param include_drafts [Boolean] Whether draft back cover copy is allowed.
      #
      # @return [void]
      def self.write_fragments(paths, include_drafts: false)
        paths.build.mkpath
        covers = load(paths.manuscript, include_drafts:)
        %w[front back].each do |side|
          fragment = paths.build / "#{side}-cover.adoc"
          body = covers.public_send(side)
          body ? fragment.write(body, encoding: 'UTF-8') : (fragment.delete if fragment.file?)
        end
      end

      # Extracts unescaped cover attributes from an Asciidoctor document header.
      #
      # @param header [Asciidoctor::Document] Parsed document header.
      #
      # @return [Hash{Symbol => String}]
      def self.header_attributes(header)
        {
          title: CGI.unescapeHTML(header.doctitle(sanitize: true)),
          subtitle: unescaped_attr(header, 'book-subtitle'),
          subtitle_subtext: unescaped_attr(header, 'book-subtitle-subtext'),
          byline: unescaped_attr(header, 'book-byline'),
          front_image: unescaped_attr(header, 'front-cover-image'),
          back_image: unescaped_attr(header, 'back-cover-image'),
        }
      end

      # Reads back cover copy when present and permitted by draft settings.
      #
      # @param path [Pathname] Back cover file path.
      # @param include_drafts [Boolean] Whether draft copy is allowed.
      #
      # @return [String, nil]
      def self.read_back_copy(path, include_drafts:)
        path.read(encoding: 'UTF-8') if path.file? && (include_drafts || !Draft.draft?(path))
      end

      # Reads and HTML-unescapes a header attribute.
      #
      # @param header [Asciidoctor::Document] Parsed document header.
      # @param name [String] Attribute name.
      #
      # @return [String]
      def self.unescaped_attr(header, name) = CGI.unescapeHTML(header.attr(name, ''))

      private_class_method :header_attributes, :read_back_copy, :unescaped_attr

      # Initializes cover board values.
      #
      # @param title [String] Book title.
      # @param subtitle [String, nil] Optional subtitle.
      # @param subtitle_subtext [String, nil] Optional second subtitle line.
      # @param byline [String, nil] Optional author byline.
      # @param front_image [String, nil] Optional front cover image path.
      # @param back_image [String, nil] Optional back cover image path.
      # @param back [String, nil] Optional back cover body copy.
      def initialize(title:, subtitle: nil, subtitle_subtext: nil, byline: nil, front_image: nil, back_image: nil, back: nil) # rubocop:disable Metrics/ParameterLists
        @title = title
        @subtitle = subtitle
        @subtitle_subtext = subtitle_subtext
        @byline = byline
        @front_image = front_image
        @back_image = back_image
        @back = back
      end

      # Renders the AsciiDoc front cover block.
      #
      # @return [String]
      def front
        lines = {
          'cover-title' => @title, 'cover-subtitle' => @subtitle,
          'cover-subtitle-subtext' => @subtitle_subtext, 'byline' => @byline
        }
        body = lines.filter_map { |role, text| "[.#{role}]\n#{text}" unless text.to_s.empty? }.join("\n\n")
        cover('front', body, image: @front_image)
      end

      # Renders the AsciiDoc back cover block when back copy is present.
      #
      # @return [String, nil]
      def back
        cover('back', @back, image: @back_image) unless @back.to_s.strip.empty?
      end

      private

      # Wraps cover body and optional full-bleed cover art in an AsciiDoc example block.
      #
      # @param side [String] Cover side (`front` or `back`).
      # @param body [String] Cover copy.
      # @param image [String, nil] Optional image filename.
      #
      # @return [String]
      def cover(side, body, image: nil)
        has_art = !image.to_s.strip.empty?
        roles = has_art ? '.book-cover.has-art' : '.book-cover'
        content = has_art ? "[.cover-art]\nimage::#{image.strip}[\"\"]\n\n#{body.rstrip}" : body.rstrip
        "[##{side}-cover#{roles}]\n====\n#{content}\n====\n"
      end
    end
  end
end
