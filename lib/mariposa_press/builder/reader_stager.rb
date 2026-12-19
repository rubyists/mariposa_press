# frozen_string_literal: true

require 'fileutils'
require_relative '../paths'

module Rubyists
  module MariposaPress
    # Composed helper classes supporting {Builder}.
    module BuilderSupport
      # Copies gem reader assets into `build/reader/` and returns rewritten `reader.adoc` source.
      class ReaderStager
        # Initializes a stager for the given book {Paths}.
        #
        # @param paths [Paths] Book paths.
        def initialize(paths)
          @paths = paths
        end

        # Stages CSS, JavaScript, and proof source files and returns rewritten reader AsciiDoc.
        #
        # @return [String]
        def stage
          assets = Paths.assets_dir
          copy_assets(assets, @paths.build / 'reader')
          rewrite_reader_source(assets / 'reader.adoc')
        end

        private

        # Copies reader stylesheets, scripts, and proof manuscript into `destination`.
        #
        # @param assets [Pathname] Gem assets directory.
        # @param destination [Pathname] Build reader directory.
        #
        # @return [void]
        def copy_assets(assets, destination)
          (destination / 'proof').mkpath
          FileUtils.cp(assets / 'reader' / 'reader.css', destination / 'reader.css')
          FileUtils.cp(assets / 'reader' / 'reader.js', destination / 'reader.js')
          FileUtils.cp(assets / 'reader' / 'proof' / 'book.adoc', destination / 'proof' / 'book.adoc')
        end

        # Rewrites relative asset includes in `reader.adoc` to point at `build/reader/`.
        #
        # @param reader_file [Pathname] Gem `reader.adoc` template.
        #
        # @return [String]
        def rewrite_reader_source(reader_file)
          reader_file.read(encoding: 'UTF-8')
            .gsub(':stylesheet: reader/reader.css', ':stylesheet: build/reader/reader.css')
            .gsub('include::reader/', 'include::build/reader/')
        end
      end
    end
  end
end
