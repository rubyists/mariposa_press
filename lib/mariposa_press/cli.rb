# frozen_string_literal: true

require_relative 'cli/commands'
require_relative 'cli/option_parser'

module Rubyists
  module MariposaPress
    # Command-line entry point for the `mariposa_press` executable.
    class CLI
      # Parses arguments and runs the requested CLI command.
      #
      # @param argv [Array<String>] Command-line arguments.
      # @param io [IO] Standard output stream.
      # @param err [IO] Standard error stream.
      #
      # @return [Integer] Process exit code.
      def self.run(argv = ARGV, io: $stdout, err: $stderr) = new(io:, err:).run(argv)

      # Initializes a CLI runner composing option builder and command dispatcher.
      #
      # @param io [IO] Standard output stream.
      # @param err [IO] Standard error stream.
      def initialize(io: $stdout, err: $stderr)
        @io = io
        @err = err
        @options = CLISupport::OptionBuilder.new(io:)
        @commands = CLISupport::Commands.new(io:, err:)
      end

      # Executes `argv` and converts uncaught runtime errors into exit status `1`.
      #
      # @param argv [Array<String>] Command-line arguments.
      #
      # @return [Integer] Process exit code.
      def run(argv)
        opts = @options.default_options
        parser = @options.build(opts)
        args = parser.parse(argv.dup)
        @commands.call(args.shift || 'build', args, opts, parser)
      rescue StandardError => e
        @err.puts "error: #{e.message}"
        1
      end
    end
  end
end
