# frozen_string_literal: true

require_relative '../draft'

module Rubyists
  module MariposaPress
    module BuilderSupport
      # Collects ordered manuscript sources and writes `build/manuscript.adoc`.
      class ManifestWriter
        # Initializes a manifest writer from book paths and configuration.
        #
        # @param paths [Paths] Book paths.
        # @param config [Config] Book configuration.
        def initialize(paths:, config:)
          @paths = paths
          @config = config
        end

        # Writes `build/manuscript.adoc` and returns the number of included chapters.
        #
        # @param include_drafts [Boolean] Whether draft files are included.
        # @param index_path [Pathname, String, nil] Optional back-matter index path.
        #
        # @return [Integer] Included chapter count.
        def write_manifest(include_drafts:, index_path:)
          @paths.build.mkpath
          chapters = chapter_sources(include_drafts:)
          raise 'No published chapters to build (pass -D / --drafts to include drafts).' if chapters.empty?

          lines = build_manifest_lines(chapters, include_drafts:, index_path:)
          (@paths.build / 'manuscript.adoc').write(lines.join("\n"), encoding: 'UTF-8')
          chapters.size
        end

        # Collects ordered AsciiDoc source files for plain-text export.
        #
        # @param include_drafts [Boolean] Whether draft files are included.
        # @param index_path [Pathname, String, nil] Optional back-matter index path.
        #
        # @return [Array<Pathname>]
        def text_sources(include_drafts:, index_path:)
          front = existing_file(@paths.build / 'front-cover.adoc')
          back = existing_file(@paths.build / 'back-cover.adoc')
          [*front, *chapter_sources(include_drafts:), *back_matter_sources(include_drafts:, index_path:), *back]
        end

        # Returns sorted chapter paths eligible for the requested draft mode.
        #
        # @param include_drafts [Boolean] Whether draft chapters are included.
        #
        # @return [Array<Pathname>]
        def chapter_sources(include_drafts:)
          @paths.chapters.glob('*.adoc').sort.select { |src| include_file?(src, include_drafts:) }
        end

        private

        # Builds the full array of AsciiDoc include lines for `build/manuscript.adoc`.
        #
        # @param chapters [Array<Pathname>] Eligible chapter files.
        # @param include_drafts [Boolean] Whether drafts are included.
        # @param index_path [Pathname, String, nil] Optional index path.
        #
        # @return [Array<String>]
        def build_manifest_lines(chapters, include_drafts:, index_path:)
          header = @paths.book.read(encoding: 'UTF-8').split(/\R\R/, 2).first
          sources = html_sources(chapters, include_drafts:, index_path:)
          [header, '', *sources.flat_map { |src| ["include::{docdir}/#{relative_to_root(src)}[]", ''] }]
        end

        # Collects all included AsciiDoc fragments in HTML reading order.
        #
        # @param chapters [Array<Pathname>] Eligible chapter files.
        # @param include_drafts [Boolean] Whether drafts are included.
        # @param index_path [Pathname, String, nil] Optional index path.
        #
        # @return [Array<Pathname>]
        def html_sources(chapters, include_drafts:, index_path:)
          front = [@paths.build / 'front-cover.adoc']
          frontispiece = include_file?(@paths.frontispiece, include_drafts:) ? [@paths.frontispiece] : []
          back = existing_file(@paths.build / 'back-cover.adoc')
          front + frontispiece + chapters + back_matter_sources(include_drafts:, index_path:) + back
        end

        # Collects optional epilogue, soundtrack, and index files in reading order.
        #
        # @param include_drafts [Boolean] Whether drafts are included.
        # @param index_path [Pathname, String, nil] Optional index path.
        #
        # @return [Array<Pathname>]
        def back_matter_sources(include_drafts:, index_path:)
          candidates = [@paths.epilogue, @paths.soundtrack, resolve_index(index_path)].compact
          candidates.select { |path| include_file?(path, include_drafts:) }
        end

        # Resolves the back-matter index file from explicit argument, config, or default path.
        #
        # @param index_path [Pathname, String, nil] Explicit index path override.
        #
        # @return [Pathname, nil]
        def resolve_index(index_path)
          return resolve_explicit(index_path) if index_path
          return @config.archive_index_output if @config.archive? && @config.archive_index_output&.file?

          default = @paths.manuscript / 'index-500.adoc'
          default if default.file?
        end

        # Expands an explicit index path relative to the book root when needed.
        #
        # @param index_path [Pathname, String] Explicit path.
        #
        # @return [Pathname]
        def resolve_explicit(index_path)
          path = Pathname(index_path)
          path.absolute? ? path : (@paths.root / path)
        end

        # Reports whether `path` exists and is permitted in the current draft mode.
        #
        # @param path [Pathname] Candidate file.
        # @param include_drafts [Boolean] Whether drafts are allowed.
        #
        # @return [Boolean]
        def include_file?(path, include_drafts:) = path.file? && (include_drafts || !Draft.draft?(path))

        # Wraps `path` in an array when the file exists, otherwise returns `[]`.
        #
        # @param path [Pathname] Candidate file.
        #
        # @return [Array<Pathname>]
        def existing_file(path) = path.file? ? [path] : []

        # Formats `path` relative to the book root directory.
        #
        # @param path [Pathname] Source path.
        #
        # @return [String]
        def relative_to_root(path) = path.expand_path.relative_path_from(@paths.root).to_s
      end
    end
  end
end
