# frozen_string_literal: true

require 'asciidoctor'
require 'cgi'
require_relative 'draft'

module MariposaPress
  # Generates AsciiDoc front and back cover boards from manuscript/book.adoc
  # attributes and optional manuscript/back-cover.adoc copy.
  class Covers
    def self.load(manuscript, include_drafts: false)
      manuscript = Pathname(manuscript)
      header = Asciidoctor.load_file((manuscript / 'book.adoc').to_s, safe: :safe, parse_header_only: true)
      back = manuscript / 'back-cover.adoc'
      copy = back.read(encoding: 'UTF-8') if back.file? && (include_drafts || !Draft.draft?(back))
      new(
        title: CGI.unescapeHTML(header.doctitle(sanitize: true)),
        subtitle: CGI.unescapeHTML(header.attr('book-subtitle', '')),
        byline: CGI.unescapeHTML(header.attr('book-byline', '')),
        front_image: CGI.unescapeHTML(header.attr('front-cover-image', '')),
        back_image: CGI.unescapeHTML(header.attr('back-cover-image', '')),
        back: copy
      )
    end

    def initialize(title:, subtitle: nil, byline: nil, front_image: nil, back_image: nil, back: nil)
      @title = title
      @subtitle = subtitle
      @byline = byline
      @front_image = front_image
      @back_image = back_image
      @back = back
    end

    def front
      lines = { 'cover-title' => @title, 'cover-subtitle' => @subtitle, 'byline' => @byline }
      body = lines.filter_map { |role, text| "[.#{role}]\n#{text}" unless text.to_s.empty? }.join("\n\n")
      cover('front', body, image: @front_image)
    end

    def back
      cover('back', @back, image: @back_image) unless @back.to_s.strip.empty?
    end

    private

    def cover(side, body, image: nil)
      has_art = !image.to_s.strip.empty?
      roles = has_art ? '.book-cover.has-art' : '.book-cover'
      content = has_art ? "[.cover-art]\nimage::#{image.strip}[\"\"]\n\n#{body.rstrip}" : body.rstrip
      "[##{side}-cover#{roles}]\n====\n#{content}\n====\n"
    end
  end
end
