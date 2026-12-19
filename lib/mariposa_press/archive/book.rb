# frozen_string_literal: true

require_relative 'chapter'

module Rubyists
  module MariposaPress
    module Archive
      # Loads manuscript chapters and attaches frontispiece photographs to Chapter 1.
      class Book
        # Pattern matching numeric chapter stems (`01`, `02`, ...).
        NUMERIC_STEM = /\A\d+\z/

        # Loads a manuscript {Book} view for `paths` and optional cover digest index.
        #
        # @param paths [Paths] Book paths.
        # @param covers [DigestIndex, nil] Archive cover digest index.
        #
        # @return [Book]
        def self.load(paths:, covers: nil) = new(paths:, covers:)

        # Initializes a manuscript book loader.
        #
        # @param paths [Paths] Book paths.
        # @param covers [DigestIndex, nil] Archive cover digest index.
        def initialize(paths:, covers: nil)
          @paths = paths
          @covers = covers
        end

        # Returns loaded chapters, optionally including drafts, with frontispiece photos attached.
        #
        # @param include_drafts [Boolean] Whether to include draft chapters.
        #
        # @return [Array<Chapter>]
        def chapters(include_drafts: false)
          list = include_drafts ? all_chapters : all_chapters.reject(&:draft?)
          attach_frontispiece(list, include_drafts:)
        end

        # @return [Boolean] Whether any numeric chapter is currently a draft.
        def skipped_drafts? = all_chapters.any?(&:draft?)

        # @return [Array<Pathname>] All sorted `.adoc` files in the chapters directory.
        def all_chapter_files = @paths.chapters.glob('*.adoc').sort

        # Reports whether the epilogue file is present and included for the current mode.
        #
        # @param include_drafts [Boolean] Whether drafts are included.
        #
        # @return [Boolean]
        def epilogue?(include_drafts: false)
          @paths.epilogue.file? && (include_drafts || !Chapter.draft?(@paths.epilogue))
        end

        private

        # Loads and memoizes all numeric chapters.
        #
        # @return [Array<Chapter>]
        def all_chapters
          @all_chapters ||= numeric_chapter_files.map do |path|
            Chapter.load(path, images_dir: @paths.images, covers: @covers)
          end
        end

        # Filters chapter files to numeric stems only.
        #
        # @return [Array<Pathname>]
        def numeric_chapter_files
          all_chapter_files.select { |path| path.basename('.adoc').to_s.match?(NUMERIC_STEM) }
        end

        # Attaches frontispiece photograph matches to Chapter 1 when present.
        #
        # @param list [Array<Chapter>] Chapters list.
        # @param include_drafts [Boolean] Whether draft frontispiece is allowed.
        #
        # @return [Array<Chapter>]
        def attach_frontispiece(list, include_drafts:)
          extra = frontispiece_photos(include_drafts:)
          return list if extra.empty?

          list.map { |chapter| chapter.number == 1 ? chapter.with_extra_photos(extra) : chapter }
        end

        # Extracts matched archive photo numbers from the frontispiece if included.
        #
        # @param include_drafts [Boolean] Whether draft frontispiece is allowed.
        #
        # @return [Set<Integer>]
        def frontispiece_photos(include_drafts:)
          fp = @paths.frontispiece
          return Set.new unless fp.file? && (include_drafts || !Chapter.draft?(fp))

          Chapter.match_photos(fp.read(encoding: 'UTF-8'), @paths.images, @covers)
        end
      end
    end
  end
end
