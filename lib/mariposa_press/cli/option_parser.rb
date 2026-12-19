# frozen_string_literal: true

require 'optparse'
require_relative '../version'

module Rubyists
  module MariposaPress
    # Composed helper classes supporting {CLI}.
    module CLISupport
      # Builds default CLI options and configures an `OptionParser` instance.
      class OptionBuilder
        # Usage banner printed in `--help` output.
        BANNER = 'Usage: mariposa_press [options] ' \
                 '[new|build|html|txt|proof|status|words|index|check|soundtrack|spotify|access|clean|version]'

        # Default option values cloned per CLI invocation.
        DEFAULTS = {
          drafts: false, index: nil, out: nil, output: nil, chapters: false, target: nil,
          probe: false, json: false, title: 'My Book', subtitle: nil, byline: 'author'
        }.freeze

        # Initializes an option builder with an output stream for `--version` / `--help`.
        #
        # @param io [IO] Output stream.
        def initialize(io: $stdout)
          @io = io
        end

        # Returns fresh default CLI option values.
        #
        # @return [Hash{Symbol => Object}]
        def default_options = DEFAULTS.merge(dir: Dir.pwd)

        # Builds an `OptionParser` populating `opts`.
        #
        # @param opts [Hash{Symbol => Object}] Mutable options hash.
        #
        # @return [OptionParser]
        def build(opts)
          OptionParser.new do |parser|
            parser.banner = BANNER
            add_build_options(parser, opts)
            add_utility_options(parser, opts)
            add_scaffold_options(parser, opts)
            add_meta_options(parser)
          end
        end

        private

        # Registers book directory, draft gating, and output path options.
        #
        # @param parser [OptionParser] Target parser.
        # @param opts [Hash] Mutable options hash.
        #
        # @return [void]
        def add_build_options(parser, opts)
          parser.on('-C', '--dir DIR', 'Book directory (default: current directory)') { |val| opts[:dir] = val }
          parser.on('-D', '--drafts', 'Include draft files marked // draft: true') { opts[:drafts] = true }
          parser.on('--index PATH', 'Include a back-matter index AsciiDoc file') { |val| opts[:index] = val }
          parser.on('-o', '--output PATH', 'Output path (index command)') { |val| opts[:output] = val }
          parser.on('--out DIR', 'Custom output directory for HTML and plain text') { |val| opts[:out] = val }
        end

        # Registers options for `words`, `spotify`, and `access` commands.
        #
        # @param parser [OptionParser] Target parser.
        # @param opts [Hash] Mutable options hash.
        #
        # @return [void]
        def add_utility_options(parser, opts)
          parser.on('--chapters', 'Print per-chapter counts (words command)') { opts[:chapters] = true }
          parser.on('--target N', Integer, 'Target total word count (words command)') { |val| opts[:target] = val }
          parser.on('--probe', 'Inspect a single Spotify URL without writing cache (spotify resolve)') { opts[:probe] = true }
          parser.on('--json', 'Emit raw JSON output (access logs)') { opts[:json] = true }
        end

        # Registers options for `new` scaffolding.
        #
        # @param parser [OptionParser] Target parser.
        # @param opts [Hash] Mutable options hash.
        #
        # @return [void]
        def add_scaffold_options(parser, opts)
          parser.on('--title TITLE', 'Book title (new command)') { |val| opts[:title] = val }
          parser.on('--subtitle TEXT', 'Book subtitle (new command)') { |val| opts[:subtitle] = val }
          parser.on('--byline NAME', 'Author byline (new command)') { |val| opts[:byline] = val }
        end

        # Registers `--version` and `--help` flags.
        #
        # @param parser [OptionParser] Target parser.
        #
        # @return [void]
        def add_meta_options(parser)
          parser.on('-v', '--version', 'Show version') do
            @io.puts "mariposa_press #{VERSION}"
            exit 0
          end
          parser.on('-h', '--help', 'Show this help') do
            @io.puts parser
            exit 0
          end
        end
      end
    end
  end
end
