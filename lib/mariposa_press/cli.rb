# frozen_string_literal: true

require 'optparse'
require_relative 'archive/auditor'
require_relative 'archive/index_renderer'
require_relative 'builder'
require_relative 'cloudflare_access'
require_relative 'config'
require_relative 'paths'
require_relative 'soundtrack'
require_relative 'spotify_resolver'
require_relative 'version'
require_relative 'word_count'

module MariposaPress
  class CLI
    def self.run(argv = ARGV, io: $stdout, err: $stderr)
      new(io: io, err: err).run(argv)
    end

    def initialize(io: $stdout, err: $stderr)
      @io = io
      @err = err
    end

    def run(argv)
      opts = {
        dir: Dir.pwd,
        drafts: false,
        index: nil,
        out: nil,
        output: nil,
        chapters: false,
        target: nil,
        probe: false,
        json: false,
        title: 'My Book',
        subtitle: nil,
        byline: 'author'
      }

      parser = build_parser(opts)
      args = parser.parse(argv.dup)
      command = args.shift || 'build'

      case command
      when 'new'
        target_dir = args.shift
        raise OptionParser::MissingArgument, 'target directory required (e.g. mariposa_press new my-book)' unless target_dir

        Builder.scaffold(target_dir, title: opts[:title], subtitle: opts[:subtitle], byline: opts[:byline], io: @io)
      when 'build', 'html', 'txt'
        paths, config = load_context(opts)
        Builder.new(paths, config: config, io: @io, err: @err)
               .public_send(command, include_drafts: opts[:drafts], index_path: opts[:index])
      when 'proof', 'status', 'clean'
        paths, config = load_context(opts)
        Builder.new(paths, config: config, io: @io, err: @err).public_send(command)
      when 'words'
        paths, config = load_context(opts)
        target = opts[:target] || config.words_target
        WordCount.report(paths, by_chapter: opts[:chapters], target: target, io: @io)
      when 'index'
        paths, config = load_context(opts)
        out_path = if opts[:output]
                     config.resolve_path(opts[:output])
                   elsif opts[:drafts]
                     config.archive_draft_index_output
                   else
                     config.archive_index_output
                   end
        Archive::IndexRenderer.for_project(paths: paths, config: config)
                              .write(out_path, include_drafts: opts[:drafts], io: @io)
      when 'check'
        paths, config = load_context(opts)
        ok = Archive::Auditor.new(paths: paths, config: config).check(io: @io, err: @err)
        return ok ? 0 : 1
      when 'soundtrack'
        paths, config = load_context(opts)
        SoundtrackGenerator.new(paths: paths, config: config, io: @io).run
      when 'spotify'
        sub = args.shift
        sub = 'resolve' if sub.nil?
        unless sub == 'resolve'
          @err.puts "Unknown spotify subcommand: #{sub} (expected: resolve)"
          return 1
        end
        _paths, config = load_context(opts)
        SpotifyResolver.for_project(config: config, io: @io).run(probe: opts[:probe])
      when 'access'
        return run_access(args, opts)
      when 'version'
        @io.puts "mariposa_press #{VERSION}"
      else
        @err.puts "Unknown command: #{command}\n\n#{parser}"
        return 1
      end
      0
    rescue StandardError => e
      @err.puts "error: #{e.message}"
      1
    end

    private

    def load_context(opts)
      paths = Paths.for(opts[:dir], out_dir: opts[:out])
      [paths, Config.load(paths.root)]
    end

    def run_access(args, opts)
      sub = args.shift
      paths, config = load_context(opts)
      access = CloudflareAccess.for_project(paths: paths, config: config, io: @io, err: @err)
      case sub
      when 'logs'
        limit = args.first ? Integer(args.first) : 15
        access.logs(limit: limit, json: opts[:json]) ? 0 : 1
      when 'logout'
        access.logout(args) ? 0 : 1
      else
        @err.puts 'Usage: mariposa_press access [logs [--json] [limit] | logout <email> ...]'
        1
      end
    end

    def build_parser(opts)
      OptionParser.new do |o|
        o.banner = 'Usage: mariposa_press [options] [new|build|html|txt|proof|status|words|index|check|soundtrack|spotify|access|clean|version]'
        o.on('-C', '--dir DIR', 'Book directory (default: current directory)') { |v| opts[:dir] = v }
        o.on('-D', '--drafts', 'Include draft files marked // draft: true') { opts[:drafts] = true }
        o.on('--index PATH', 'Include a back-matter index AsciiDoc file') { |v| opts[:index] = v }
        o.on('-o', '--output PATH', 'Output path (index command)') { |v| opts[:output] = v }
        o.on('--out DIR', 'Custom output directory for HTML and plain text') { |v| opts[:out] = v }
        o.on('--chapters', 'Print per-chapter counts (words command)') { opts[:chapters] = true }
        o.on('--target N', Integer, 'Target total word count (words command)') { |v| opts[:target] = v }
        o.on('--probe', 'Inspect a single Spotify URL without writing cache (spotify resolve)') { opts[:probe] = true }
        o.on('--json', 'Emit raw JSON output (access logs)') { opts[:json] = true }
        o.on('--title TITLE', 'Book title (new command)') { |v| opts[:title] = v }
        o.on('--subtitle TEXT', 'Book subtitle (new command)') { |v| opts[:subtitle] = v }
        o.on('--byline NAME', 'Author byline (new command)') { |v| opts[:byline] = v }
        o.on('-v', '--version', 'Show version') do
          @io.puts "mariposa_press #{VERSION}"
          exit 0
        end
        o.on('-h', '--help', 'Show this help') do
          @io.puts o
          exit 0
        end
      end
    end
  end
end
