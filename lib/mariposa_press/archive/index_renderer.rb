# frozen_string_literal: true

require 'fileutils'
require_relative 'book'
require_relative 'chapter_map'
require_relative 'collection'
require_relative 'index_notes'

module Rubyists
  module MariposaPress
    module Archive
      # Renders a chapter-grouped AsciiDoc index from an archive of published posts.
      class IndexRenderer
        # Immutable summary returned by {#render} and {#write}.
        Result = Data.define(:content, :total_posts, :chapters_rendered, :goal)

        # Builds an {IndexRenderer} configured from a book's paths and `mariposa.yml`.
        #
        # @param paths [Paths] Book paths.
        # @param config [Config] Book configuration.
        #
        # @return [IndexRenderer]
        def self.for_project(paths:, config:)
          cfg = config.archive
          raise 'No archive: section configured in mariposa.yml' unless cfg

          collection = Collection.load(
            posts_dir: config.archive_posts_dir, static_dir: config.archive_static_dir, goal: config.archive_goal,
          )
          book = Book.load(paths:, covers: collection.covers)
          new(collection:, book:, chapter_map: ChapterMap.load(config.archive_chapter_map), options: cfg)
        end

        # Initializes an index renderer with composed archive collaborators.
        #
        # @param collection [Collection] Published archive posts.
        # @param book [Book] Manuscript book loader.
        # @param chapter_map [ChapterMap] Chapter-to-post mapping.
        # @param options [Hash] Archive rendering options.
        def initialize(collection:, book:, chapter_map:, options: {})
          @collection = collection
          @book = book
          @chapter_map = chapter_map
          @notes = IndexNotes.new(collection:, book:, options:)
        end

        # Renders the chapter-grouped AsciiDoc index and returns a {Result}.
        #
        # @param include_drafts [Boolean] Whether to include draft chapters and reveal entry.
        #
        # @return [Result]
        def render(include_drafts: false)
          sections = chapter_sections(include_drafts:)
          reveal = @notes.show_reveal?(include_drafts:)
          body = @notes.header_lines(include_drafts:, reveal:) + sections.flatten
          body.concat(@notes.reveal_lines) if reveal
          content = "#{body.join("\n").rstrip}\n"
          Result.new(content:, total_posts: @collection.size, chapters_rendered: sections.size, goal: @collection.goal)
        end

        # Renders and writes the index to `output_path`, logging a summary line.
        #
        # @param output_path [Pathname] Destination `.adoc` path.
        # @param include_drafts [Boolean] Whether to include drafts.
        # @param io [IO] Output stream.
        #
        # @return [Result]
        def write(output_path, include_drafts: false, io: $stdout)
          result = render(include_drafts:)
          FileUtils.mkdir_p(output_path.dirname)
          output_path.write(result.content, encoding: 'UTF-8')
          report(output_path, result, include_drafts:, io:)
          result
        end

        private

        # Renders all non-empty chapter sections.
        #
        # @param include_drafts [Boolean] Whether drafts are included.
        #
        # @return [Array<Array<String>>]
        def chapter_sections(include_drafts:)
          @book.chapters(include_drafts:).filter_map { |chapter| render_chapter(chapter) }
        end

        # Renders a single chapter's index entries.
        #
        # @param chapter [Chapter] Target chapter.
        #
        # @return [Array<String>, nil]
        def render_chapter(chapter)
          timeline = timeline_set(chapter.number)
          numbers = (timeline | (chapter.photo_numbers & @collection.numbers)).sort
          return if numbers.empty?

          [chapter.heading, '', '[.rambling-index]'] + render_entries(numbers, chapter, timeline)
        end

        # Returns the set of published post numbers mapped to `chapter_number`.
        #
        # @param chapter_number [Integer] Manuscript chapter number.
        #
        # @return [Set<Integer>]
        def timeline_set(chapter_number)
          @chapter_map.numbers_for(chapter_number).select { |num| @collection.include?(num) }.to_set
        end

        # Renders definition-list entries for `numbers` within `chapter`.
        #
        # @param numbers [Array<Integer>] Sorted post numbers.
        # @param chapter [Chapter] Target chapter.
        # @param timeline [Set<Integer>] Post numbers from the chapter timeline map.
        #
        # @return [Array<String>]
        def render_entries(numbers, chapter, timeline)
          numbers.flat_map do |num|
            photo_only = chapter.photo_numbers.include?(num) && !timeline.include?(num)
            @collection.fetch(num).to_index_entry(photograph: photo_only)
          end
        end

        # Prints a one-line status report after writing the index file.
        #
        # @param output_path [Pathname] Written file path.
        # @param result [Result] Rendered result.
        # @param include_drafts [Boolean] Whether drafts were included.
        # @param io [IO] Output stream.
        #
        # @return [void]
        def report(output_path, result, include_drafts:, io:)
          mode = include_drafts ? 'including drafts' : 'published chapters'
          io.puts "index: #{output_path} (#{result.chapters_rendered} chapters, #{mode}; #{report_tail(result)})"
        end

        # Formats the post-count suffix for {#report}.
        #
        # @param result [Result] Rendered result.
        #
        # @return [String]
        def report_tail(result)
          return "#{result.total_posts} published" unless result.goal

          remaining = [result.goal - result.total_posts, 0].max
          "#{result.total_posts}/#{result.goal} published, #{remaining} left"
        end
      end
    end
  end
end
