# frozen_string_literal: true

require 'optparse'
require_relative 'builder'
require_relative 'paths'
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
        chapters: false,
        target: nil,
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
        paths = Paths.for(opts[:dir], out_dir: opts[:out])
        Builder.new(paths, io: @io).public_send(command, include_drafts: opts[:drafts], index_path: opts[:index])
      when 'proof', 'status', 'clean'
        paths = Paths.for(opts[:dir], out_dir: opts[:out])
        Builder.new(paths, io: @io).public_send(command)
      when 'words'
        paths = Paths.for(opts[:dir], out_dir: opts[:out])
        WordCount.report(paths, by_chapter: opts[:chapters], target: opts[:target], io: @io)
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

    def build_parser(opts)
      OptionParser.new do |o|
        o.banner = 'Usage: mariposa_press [options] [new|build|html|txt|proof|status|words|clean|version]'
        o.on('-C', '--dir DIR', 'Book directory (default: current directory)') { |v| opts[:dir] = v }
        o.on('-D', '--drafts', 'Include draft files marked // draft: true') { opts[:drafts] = true }
        o.on('--index PATH', 'Include a back-matter index AsciiDoc file') { |v| opts[:index] = v }
        o.on('--out DIR', 'Custom output directory for HTML and plain text') { |v| opts[:out] = v }
        o.on('--chapters', 'Print per-chapter counts (words command)') { opts[:chapters] = true }
        o.on('--target N', Integer, 'Target total word count (words command)') { |v| opts[:target] = v }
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
