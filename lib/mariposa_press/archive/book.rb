# frozen_string_literal: true

require 'set'
require_relative 'chapter'

module MariposaPress
  module Archive
    # Loads manuscript chapters and attaches frontispiece photographs to Chapter 1.
    class Book
      NUMERIC_STEM = /\A\d+\z/

      def self.load(paths:, covers: nil)
        new(paths: paths, covers: covers)
      end

      def initialize(paths:, covers: nil)
        @paths = paths
        @covers = covers
      end

      def chapters(include_drafts: false)
        list = include_drafts ? all_chapters : all_chapters.reject(&:draft?)
        attach_frontispiece(list, include_drafts: include_drafts)
      end

      def skipped_drafts?   = all_chapters.any?(&:draft?)
      def all_chapter_files = @paths.chapters.glob('*.adoc').sort

      def epilogue?(include_drafts: false)
        @paths.epilogue.file? && (include_drafts || !Chapter.draft?(@paths.epilogue))
      end

      private

      def all_chapters
        @all_chapters ||= numeric_chapter_files.map do |path|
          Chapter.load(path, images_dir: @paths.images, covers: @covers)
        end
      end

      def numeric_chapter_files
        all_chapter_files.select { |path| path.basename('.adoc').to_s.match?(NUMERIC_STEM) }
      end

      def attach_frontispiece(list, include_drafts:)
        extra = frontispiece_photos(include_drafts: include_drafts)
        return list if extra.empty?

        list.map { |ch| ch.number == 1 ? ch.with_extra_photos(extra) : ch }
      end

      def frontispiece_photos(include_drafts:)
        fp = @paths.frontispiece
        return Set.new unless fp.file? && (include_drafts || !Chapter.draft?(fp))

        Chapter.match_photos(fp.read(encoding: 'UTF-8'), @paths.images, @covers)
      end
    end
  end
end
