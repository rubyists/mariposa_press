# frozen_string_literal: true

require 'set'
require_relative '../draft'

module MariposaPress
  module Archive
    # Value object representing a manuscript chapter file and its matched photographs.
    class Chapter < Data.define(:number, :path, :title, :draft, :photo_numbers)
      HEADING     = /^==\s+(.+?)\s*$/
      IMAGE_MACRO = /^image::([^\[]+)\[/
      FILES_BLOCK = /^\[\.files\]$/

      def self.draft?(path) = Draft.draft?(path)

      def self.load(path, images_dir:, covers:)
        num = path.basename('.adoc').to_s.to_i
        text = path.read(encoding: 'UTF-8')
        new(
          number: num,
          path: path,
          title: text[HEADING, 1]&.strip || "Chapter #{num}",
          draft: draft?(path),
          photo_numbers: match_photos(text, images_dir, covers)
        )
      end

      def self.match_photos(text, images_dir, covers)
        return Set.new unless covers

        text.scan(IMAGE_MACRO).flatten.each_with_object(Set.new) do |name, found|
          found.merge(covers.numbers_for(images_dir / name.strip))
        end
      end

      def self.leftover_files_block?(path)
        path.read(encoding: 'UTF-8').match?(FILES_BLOCK)
      end

      def draft?                   = draft
      def with_extra_photos(extra) = with(photo_numbers: photo_numbers | extra)
      def heading                  = "=== Chapter #{number} · #{title}"
    end
  end
end
