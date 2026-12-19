# frozen_string_literal: true

require_relative 'index_renderer'

module Rubyists
  module MariposaPress
    module Archive
      # Verifies chapter cleanliness, chapter-map coverage, and index synchronization.
      class Auditor
        # Immutable audit report returned by {#run}.
        Report = Data.define(:errors, :result, :item_plural, :index_path) do
          # @return [Boolean] Whether zero audit issues were found.
          def ok? = errors.empty?

          # @return [Integer] Remaining posts until goal, or `0`.
          def remaining = result.goal ? [result.goal - result.total_posts, 0].max : 0
        end

        # Initializes an auditor for a configured book project.
        #
        # @param paths [Paths] Book paths.
        # @param config [Config] Book configuration.
        def initialize(paths:, config:)
          raise 'No archive: section configured in mariposa.yml' unless config.archive?

          @paths = paths
          @config = config
          @opts = config.archive
          @collection = load_collection(config)
          @book = Book.load(paths:, covers: @collection.covers)
          @chapter_map = ChapterMap.load(config.archive_chapter_map)
        end

        # Runs all audit checks and returns a {Report}.
        #
        # @return [Report]
        def run
          result = IndexRenderer.new(collection: @collection, book: @book, chapter_map: @chapter_map, options: @opts).render
          errors = leftover_files_errors + coverage_errors + index_sync_errors(result.content)
          Report.new(errors:, result:, item_plural: @opts.fetch('item_plural', 'entries'), index_path:)
        end

        # Executes {#run}, prints a human summary or error list, and returns the {Report}.
        #
        # @param io [IO] Standard output stream.
        # @param err [IO] Standard error stream.
        #
        # @return [Report]
        def check(io: $stdout, err: $stderr)
          report = run
          report.ok? ? write_ok(report, io:) : write_failures(report, err:)
          report
        end

        private

        # Loads the archive post collection from `config`.
        #
        # @param config [Config] Book configuration.
        #
        # @return [Collection]
        def load_collection(config)
          Collection.load(posts_dir: config.archive_posts_dir, static_dir: config.archive_static_dir, goal: config.archive_goal)
        end

        # @return [Pathname] Configured archive index output path.
        def index_path = @config.archive_index_output

        # @return [String] Singular item label from config.
        def item_label = @opts.fetch('item_label', 'entry')

        # Writes the success summary line.
        #
        # @param report [Report] Passing audit report.
        # @param io [IO] Output stream.
        #
        # @return [void]
        def write_ok(report, io:)
          total = report.result.total_posts
          goal_tail = report.result.goal ? "; #{report.remaining} left to #{report.result.goal}" : ''
          io.puts "OK: #{total}/#{total} published #{report.item_plural} mapped " \
                  "(#{report.result.chapters_rendered} published chapters in #{relative(index_path)}#{goal_tail})."
        end

        # Writes audit failure details.
        #
        # @param report [Report] Failing audit report.
        # @param err [IO] Error stream.
        #
        # @return [void]
        def write_failures(report, err:)
          err.puts "FAIL: #{report.errors.size} issue(s) found:"
          report.errors.each { |message| err.puts "  - #{message}" }
        end

        # Formats a path relative to the book root when possible.
        #
        # @param path [Pathname] Target path.
        #
        # @return [String]
        def relative(path)
          path.expand_path.relative_path_from(@paths.root).to_s
        rescue ArgumentError
          path.to_s
        end

        # Detects leftover `[.files]` blocks in manuscript chapter files.
        #
        # @return [Array<String>]
        def leftover_files_errors
          @book.all_chapter_files.filter_map do |path|
            "Leftover [.files] block found in #{path.basename}" if Chapter.leftover_files_block?(path)
          end
        end

        # Verifies every published post is mapped exactly once in `chapters.yml`.
        #
        # @return [Array<String>]
        def coverage_errors
          assignments = @chapter_map.assignments(@collection.size)
          map_rel = relative(@config.archive_chapter_map)
          (1..@collection.size).filter_map { |num| coverage_error(num, assignments[num], map_rel) }
        end

        # Returns an error message when post `num` is unmapped or mapped multiple times.
        #
        # @param num [Integer] Published post number.
        # @param chapters [Array<Integer>] Assigned chapter numbers.
        # @param map_rel [String] Relative path to `chapters.yml`.
        #
        # @return [String, nil]
        def coverage_error(num, chapters, map_rel)
          return format('Unmapped published %<label>s #%<num>03d in %<map>s', label: item_label, num:, map: map_rel) if chapters.empty?
          return unless chapters.size > 1

          format('Duplicate mapping for #%<num>03d in chapters %<chapters>s', num:, chapters: chapters.inspect)
        end

        # Verifies the generated index file exists and matches the current archive.
        #
        # @param expected [String] Freshly rendered index content.
        #
        # @return [Array<String>]
        def index_sync_errors(expected)
          rel = relative(index_path)
          return ["Missing #{rel} (run mariposa_press index)"] unless index_path.exist?
          return [] if index_path.read(encoding: 'UTF-8') == expected

          ["#{rel} is out of date with archive posts (run mariposa_press index)"]
        end
      end
    end
  end
end
