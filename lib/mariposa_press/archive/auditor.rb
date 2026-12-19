# frozen_string_literal: true

require_relative 'index_renderer'

module MariposaPress
  module Archive
    # Verifies chapter cleanliness, chapter-map coverage, and index synchronization.
    class Auditor
      Report = Data.define(:errors, :result, :item_plural, :index_path) do
        def ok?       = errors.empty?
        def remaining = result.goal ? [result.goal - result.total_posts, 0].max : 0
      end

      def initialize(paths:, config:)
        raise 'No archive: section configured in mariposa.yml' unless config.archive?

        @paths       = paths
        @config      = config
        @opts        = config.archive
        @collection  = Collection.load(
          posts_dir: config.archive_posts_dir,
          static_dir: config.archive_static_dir,
          goal: config.archive_goal
        )
        @book        = Book.load(paths: paths, covers: @collection.covers)
        @chapter_map = ChapterMap.load(config.archive_chapter_map)
        @index_path  = config.archive_index_output
      end

      def run
        result = IndexRenderer.new(
          collection: @collection,
          book: @book,
          chapter_map: @chapter_map,
          options: @opts
        ).render
        errors = leftover_files_errors + coverage_errors + index_sync_errors(result.content)
        Report.new(
          errors: errors,
          result: result,
          item_plural: @opts.fetch('item_plural', 'entries'),
          index_path: @index_path
        )
      end

      def check(io: $stdout, err: $stderr)
        report = run
        if report.ok?
          total = report.result.total_posts
          rel_index = relative(@index_path)
          goal_tail = report.result.goal ? "; #{report.remaining} left to #{report.result.goal}" : ''
          io.puts "OK: #{total}/#{total} published #{report.item_plural} mapped " \
                  "(#{report.result.chapters_rendered} published chapters in #{rel_index}#{goal_tail})."
          true
        else
          err.puts "FAIL: #{report.errors.size} issue(s) found:"
          report.errors.each { |e| err.puts "  - #{e}" }
          false
        end
      end

      private

      def item_label = @opts.fetch('item_label', 'entry')

      def relative(path)
        path.expand_path.relative_path_from(@paths.root).to_s
      rescue ArgumentError
        path.to_s
      end

      def leftover_files_errors
        @book.all_chapter_files.filter_map do |path|
          "Leftover [.files] block found in #{path.basename}" if Chapter.leftover_files_block?(path)
        end
      end

      def coverage_errors
        assignments = @chapter_map.assignments(@collection.size)
        map_rel = relative(@config.archive_chapter_map)
        (1..@collection.size).filter_map { |num| coverage_error(num, assignments[num], map_rel) }
      end

      def coverage_error(num, chapters, map_rel)
        return format("Unmapped published %<label>s #%<num>03d in %<map>s", label: item_label, num: num, map: map_rel) if chapters.empty?
        return unless chapters.size > 1

        format('Duplicate mapping for #%<num>03d in chapters %<chapters>s', num: num, chapters: chapters.inspect)
      end

      def index_sync_errors(expected)
        rel = relative(@index_path)
        return ["Missing #{rel} (run mariposa_press index)"] unless @index_path.exist?
        return [] if @index_path.read(encoding: 'UTF-8') == expected

        ["#{rel} is out of date with archive posts (run mariposa_press index)"]
      end
    end
  end
end
