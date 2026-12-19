# frozen_string_literal: true

require 'optparse'
require_relative '../archive/auditor'
require_relative '../archive/index_renderer'
require_relative '../builder'
require_relative '../cloudflare_access'
require_relative '../config'
require_relative '../paths'
require_relative '../soundtrack'
require_relative '../spotify_resolver'
require_relative '../version'
require_relative '../word_count'

module Rubyists
  module MariposaPress
    module CLISupport
      # Dispatches parsed `mariposa_press` CLI subcommands to composed domain collaborators.
      class Commands
        # Maps CLI command names to handler method names.
        DISPATCH = {
          'new' => :cmd_new, 'build' => :cmd_build_variant, 'html' => :cmd_build_variant,
          'txt' => :cmd_build_variant, 'proof' => :cmd_simple_builder, 'status' => :cmd_simple_builder,
          'clean' => :cmd_simple_builder, 'words' => :cmd_words, 'index' => :cmd_index,
          'check' => :cmd_check, 'soundtrack' => :cmd_soundtrack, 'spotify' => :cmd_spotify,
          'access' => :cmd_access, 'version' => :cmd_version
        }.freeze

        # Initializes a command dispatcher with output streams.
        #
        # @param io [IO] Standard output stream.
        # @param err [IO] Standard error stream.
        def initialize(io: $stdout, err: $stderr)
          @io = io
          @err = err
        end

        # Executes `command` and returns a POSIX exit code (`0` on success, `1` on failure).
        #
        # @param command [String] Subcommand name.
        # @param args [Array<String>] Remaining positional arguments.
        # @param opts [Hash{Symbol => Object}] Parsed CLI options.
        # @param parser [OptionParser] Parser used for unknown-command usage messages.
        #
        # @return [Integer]
        def call(command, args, opts, parser)
          handler = DISPATCH[command]
          return unknown_command(command, parser) unless handler

          send(handler, command, args, opts)
        end

        private

        # Prints an unknown-command error and returns exit code `1`.
        #
        # @param command [String] Unknown command name.
        # @param parser [OptionParser] Usage parser.
        #
        # @return [Integer]
        def unknown_command(command, parser)
          @err.puts "Unknown command: #{command}\n\n#{parser}"
          1
        end

        # Handles `mariposa_press new DIR`.
        #
        # @param _cmd [String] Command name.
        # @param args [Array<String>] Positional args.
        # @param opts [Hash] Parsed options.
        #
        # @return [Integer]
        def cmd_new(_cmd, args, opts)
          target_dir = args.shift || raise(OptionParser::MissingArgument, 'target directory required (e.g. mariposa_press new my-book)')
          Builder.scaffold(target_dir, title: opts[:title], subtitle: opts[:subtitle], byline: opts[:byline], io: @io)
          0
        end

        # Handles `build`, `html`, and `txt` commands.
        #
        # @param cmd [String] Builder method name.
        # @param _args [Array<String>] Positional args.
        # @param opts [Hash] Parsed options.
        #
        # @return [Integer]
        def cmd_build_variant(cmd, _args, opts)
          builder_for(opts).public_send(cmd, include_drafts: opts[:drafts], index_path: opts[:index])
          0
        end

        # Handles `proof`, `status`, and `clean` commands.
        #
        # @param cmd [String] Builder method name.
        # @param _args [Array<String>] Positional args.
        # @param opts [Hash] Parsed options.
        #
        # @return [Integer]
        def cmd_simple_builder(cmd, _args, opts)
          builder_for(opts).public_send(cmd)
          0
        end

        # Handles `words` word-count reporting.
        #
        # @param _cmd [String] Command name.
        # @param _args [Array<String>] Positional args.
        # @param opts [Hash] Parsed options.
        #
        # @return [Integer]
        def cmd_words(_cmd, _args, opts)
          paths, config = load_context(opts)
          WordCount.report(paths, by_chapter: opts[:chapters], target: opts[:target] || config.words_target, io: @io)
          0
        end

        # Handles `index` archive generation.
        #
        # @param _cmd [String] Command name.
        # @param _args [Array<String>] Positional args.
        # @param opts [Hash] Parsed options.
        #
        # @return [Integer]
        def cmd_index(_cmd, _args, opts)
          paths, config = load_context(opts)
          out_path = resolve_index_output(config, opts)
          Archive::IndexRenderer.for_project(paths:, config:).write(out_path, include_drafts: opts[:drafts], io: @io)
          0
        end

        # Handles `check` archive auditing.
        #
        # @param _cmd [String] Command name.
        # @param _args [Array<String>] Positional args.
        # @param opts [Hash] Parsed options.
        #
        # @return [Integer]
        def cmd_check(_cmd, _args, opts)
          paths, config = load_context(opts)
          Archive::Auditor.new(paths:, config:).check(io: @io, err: @err).ok? ? 0 : 1
        end

        # Handles `soundtrack` generation.
        #
        # @param _cmd [String] Command name.
        # @param _args [Array<String>] Positional args.
        # @param opts [Hash] Parsed options.
        #
        # @return [Integer]
        def cmd_soundtrack(_cmd, _args, opts)
          paths, config = load_context(opts)
          SoundtrackGenerator.new(paths:, config:, io: @io).run
          0
        end

        # Handles `spotify [resolve]`.
        #
        # @param _cmd [String] Command name.
        # @param args [Array<String>] Subcommand args.
        # @param opts [Hash] Parsed options.
        #
        # @return [Integer]
        def cmd_spotify(_cmd, args, opts)
          sub = args.shift || 'resolve'
          return fail_message("Unknown spotify subcommand: #{sub} (expected: resolve)") unless sub == 'resolve'

          SpotifyResolver.for_project(config: load_context(opts).last, io: @io).run(probe: opts[:probe])
          0
        end

        # Handles `access logs` and `access logout`.
        #
        # @param _cmd [String] Command name.
        # @param args [Array<String>] Subcommand and trailing args.
        # @param opts [Hash] Parsed options.
        #
        # @return [Integer]
        def cmd_access(_cmd, args, opts)
          sub = args.shift
          paths, config = load_context(opts)
          access = CloudflareAccess.for_project(paths:, config:, io: @io, err: @err)
          return run_access_logs(access, args, opts) if sub == 'logs'
          return access.logout(args).empty? ? 0 : 1 if sub == 'logout'

          fail_message('Usage: mariposa_press access [logs [--json] [limit] | logout <email> ...]')
        end

        # Prints the gem version and returns `0`.
        #
        # @param _cmd [String] Command name.
        # @param _args [Array<String>] Positional args.
        # @param _opts [Hash] Parsed options.
        #
        # @return [Integer]
        def cmd_version(_cmd, _args, _opts)
          @io.puts "mariposa_press #{VERSION}"
          0
        end

        # Executes `access logs` and returns exit status `0`.
        #
        # @param access [CloudflareAccess] Configured Cloudflare Access facade.
        # @param args [Array<String>] Remaining positional args.
        # @param opts [Hash] Parsed options.
        #
        # @return [Integer]
        def run_access_logs(access, args, opts)
          access.logs(limit: args.first ? Integer(args.first) : 15, json: opts[:json])
          0
        end

        # Writes an error message to `@err` and returns exit status `1`.
        #
        # @param message [String] Error message.
        #
        # @return [Integer]
        def fail_message(message)
          @err.puts message
          1
        end

        # Resolves the output path for the `index` command.
        #
        # @param config [Config] Book configuration.
        # @param opts [Hash] Parsed options.
        #
        # @return [Pathname]
        def resolve_index_output(config, opts)
          return config.resolve_path(opts[:output]) if opts[:output]

          opts[:drafts] ? config.archive_draft_index_output : config.archive_index_output
        end

        # Loads book {Paths} and {Config} from CLI options.
        #
        # @param opts [Hash] Parsed options.
        #
        # @return [Array(Paths, Config)]
        def load_context(opts)
          paths = Paths.for(opts[:dir], out_dir: opts[:out])
          [paths, Config.load(paths.root)]
        end

        # Instantiates a {Builder} for the active CLI context.
        #
        # @param opts [Hash] Parsed options.
        #
        # @return [Builder]
        def builder_for(opts)
          paths, config = load_context(opts)
          Builder.new(paths, config:, io: @io, err: @err)
        end
      end
    end
  end
end
