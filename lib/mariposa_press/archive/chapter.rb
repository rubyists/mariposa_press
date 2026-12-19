# frozen_string_literal: true

require_relative '../draft'

module Rubyists
  module MariposaPress
    module Archive
      # Value object representing a manuscript chapter file and its matched photographs.
      Chapter = Data.define(:number, :path, :title, :draft, :photo_numbers) do
        # Pattern extracting the chapter title from a level-2 AsciiDoc heading.
        const_set(:HEADING, /^==\s+(.+?)\s*$/) unless const_defined?(:HEADING)
        # Pattern extracting image macro filenames.
        const_set(:IMAGE_MACRO, /^image::([^\[]+)\[/) unless const_defined?(:IMAGE_MACRO)
        # Pattern detecting deprecated `[.files]` chapter blocks.
        const_set(:FILES_BLOCK, /^\[\.files\]$/) unless const_defined?(:FILES_BLOCK)

        # @param path [Pathname] Chapter file path.
        # @return [Boolean] Whether the chapter carries a draft marker.
        def self.draft?(path) = Draft.draft?(path)

        # Loads chapter metadata and matched cover photographs from disk.
        #
        # @param path [Pathname] Chapter AsciiDoc path.
        # @param images_dir [Pathname] Manuscript images directory.
        # @param covers [DigestIndex, nil] Archive cover digest index.
        #
        # @return [Chapter]
        def self.load(path, images_dir:, covers:)
          num = path.basename('.adoc').to_s.to_i
          text = path.read(encoding: 'UTF-8')
          title = text[self::HEADING, 1]&.strip || "Chapter #{num}"
          new(number: num, path:, title:, draft: draft?(path), photo_numbers: match_photos(text, images_dir, covers))
        end

        # Matches image macros in `text` against the cover digest index.
        #
        # @param text [String] AsciiDoc chapter text.
        # @param images_dir [Pathname] Manuscript images directory.
        # @param covers [DigestIndex, nil] Archive cover digest index.
        #
        # @return [Set<Integer>]
        def self.match_photos(text, images_dir, covers)
          return Set.new unless covers

          text.scan(self::IMAGE_MACRO).flatten.each_with_object(Set.new) do |name, found|
            found.merge(covers.numbers_for(images_dir / name.strip))
          end
        end

        # Reports whether a chapter file contains a leftover `[.files]` block.
        #
        # @param path [Pathname] Chapter file path.
        #
        # @return [Boolean]
        def self.leftover_files_block?(path) = path.read(encoding: 'UTF-8').match?(self::FILES_BLOCK)

        # @return [Boolean] Whether this chapter is marked as a draft.
        def draft? = draft

        # Returns a copy with additional matched photograph numbers merged in.
        #
        # @param extra [Enumerable<Integer>] Extra matched post numbers.
        #
        # @return [Chapter]
        def with_extra_photos(extra) = with(photo_numbers: photo_numbers | extra)

        # @return [String] AsciiDoc level-3 heading for index appendices.
        def heading = "=== Chapter #{number} · #{title}"
      end
    end
  end
end
