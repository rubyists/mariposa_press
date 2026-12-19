# frozen_string_literal: true

module Rubyists
  module MariposaPress
    module BuilderSupport
      # Scaffolds a new Mariposa Press book directory with starter manuscript and `mise.toml`.
      class Scaffolder
        # Default `mise.toml` template for newly scaffolded books.
        MISE_TEMPLATE = <<~TOML
          [tools]
          ruby = "4.0"

          [tasks.build]
          description = "Build published HTML and plain-text book"
          run = "mariposa_press build"

          [tasks.drafts]
          description = "Build full manuscript including drafts"
          run = "mariposa_press build -D"
        TOML

        # Default `.gitignore` template for newly scaffolded books.
        GITIGNORE_TEMPLATE = "/build/\n*.html\n*.txt\n"

        # Default back-cover starter copy.
        BACK_COVER_TEMPLATE = "[.tagline]\nA single sharp line for the back board.\n"

        # Default opening chapter starter content.
        CHAPTER_TEMPLATE = "[#chapter-1]\n== Opening\n\nStart writing here.\n"

        # Scaffolds a new book directory and logs the created path.
        #
        # @param target_dir [String, Pathname] Destination directory.
        # @param title [String] Book title.
        # @param subtitle [String, nil] Optional subtitle.
        # @param byline [String] Author byline.
        # @param io [IO] Output stream.
        #
        # @return [Pathname] Created book root path.
        def self.call(target_dir, title: 'My Book', subtitle: nil, byline: 'author', io: $stdout)
          new(target_dir, title:, subtitle:, byline:, io:).call
        end

        # Initializes a book scaffolder.
        #
        # @param target_dir [String, Pathname] Destination directory.
        # @param title [String] Book title.
        # @param subtitle [String, nil] Optional subtitle.
        # @param byline [String] Author byline.
        # @param io [IO] Output stream.
        def initialize(target_dir, title:, subtitle:, byline:, io:)
          @root = Pathname(target_dir).expand_path
          @title = title
          @subtitle = subtitle
          @byline = byline
          @io = io
        end

        # Creates directory structure and starter files without overwriting existing files.
        #
        # @return [Pathname]
        def call
          create_directories
          write_starter_files
          @io.puts "scaffolded: #{@root}"
          @root
        end

        private

        # Creates manuscript chapter and image directories.
        #
        # @return [void]
        def create_directories
          (@root / 'manuscript' / 'chapters').mkpath
          (@root / 'manuscript' / 'images').mkpath
        end

        # Writes all starter book templates if not already present.
        #
        # @return [void]
        def write_starter_files
          starter_files.each { |rel, content| write_if_missing(@root / rel, content) }
        end

        # Returns relative starter paths mapped to their default contents.
        #
        # @return [Hash{String => String}]
        def starter_files
          {
            'mise.toml' => MISE_TEMPLATE,
            '.gitignore' => GITIGNORE_TEMPLATE,
            'manuscript/book.adoc' => book_adoc_template,
            'manuscript/back-cover.adoc' => BACK_COVER_TEMPLATE,
            'manuscript/chapters/01.adoc' => CHAPTER_TEMPLATE,
            'manuscript/images/.keep' => '',
          }
        end

        # Builds starter `manuscript/book.adoc` header content.
        #
        # @return [String]
        def book_adoc_template
          subtitle_line = @subtitle ? ":book-subtitle: #{@subtitle}\n" : ":book-subtitle: A Book\n"
          "= #{@title}\n#{subtitle_line}:book-byline: #{@byline}\n" \
            ":doctype: book\n:lang: en\n:imagesdir: images\n:figure-caption!:\n\ninclude::chapters/01.adoc[]\n"
        end

        # Writes UTF-8 content to `path` unless it already exists.
        #
        # @param path [Pathname] Target file.
        # @param content [String] Starter content.
        #
        # @return [void]
        def write_if_missing(path, content)
          path.write(content, encoding: 'UTF-8') unless path.exist?
        end
      end
    end
  end
end
