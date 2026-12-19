# frozen_string_literal: true

require 'asciidoctor'

module Rubyists
  module MariposaPress
    # Executes Asciidoctor conversions in safe mode while promoting warnings and errors to exceptions.
    module AsciidoctorRunner
      # Severity levels treated as build failures.
      FAILURE_SEVERITIES = %i[WARN ERROR FATAL].freeze

      module_function

      # Converts an AsciiDoc string to standalone HTML and raises on any warning or error.
      #
      # @param source [String] AsciiDoc source text.
      # @param base_dir [Pathname, String] Base directory for includes and assets.
      # @param attributes [Hash{String => Object}] Asciidoctor document attributes.
      #
      # @return [String] Rendered HTML.
      def convert_string(source, base_dir:, attributes: {})
        dir = base_dir.to_s
        with_clean_logger('Asciidoctor build failed') do
          Asciidoctor.convert(source, safe: :safe, base_dir: dir, standalone: true, attributes: attributes.merge('docdir' => dir))
        end
      end

      # Converts an AsciiDoc file to a string forwarding keyword options to `Asciidoctor.convert_file`
      # and raises on any warning or error.
      #
      # @param path [Pathname, String] Source AsciiDoc file.
      #
      # @return [String] Rendered document output.
      def convert_file(path, **)
        with_clean_logger("AsciiDoc error converting #{path}") do
          Asciidoctor.convert_file(path.to_s, safe: :safe, to_file: false, **)
        end
      end

      # Captures Asciidoctor logs during a block and raises if any warning or error occurs.
      #
      # @param prefix [String] Error message prefix on failure.
      # @yield Block invoking Asciidoctor.
      #
      # @return [Object] Result of the block.
      def with_clean_logger(prefix)
        logger, previous = swap_logger(Asciidoctor::MemoryLogger.new)
        result = yield
        verify_logger!(logger, prefix)
        result
      ensure
        Asciidoctor::LoggerManager.logger = previous if previous
      end

      # Replaces the active Asciidoctor logger and returns `[new_logger, previous_logger]`.
      #
      # @param logger [Asciidoctor::Logger] Replacement logger.
      #
      # @return [Array<Asciidoctor::Logger>]
      def swap_logger(logger)
        previous = Asciidoctor::LoggerManager.logger
        Asciidoctor::LoggerManager.logger = logger
        [logger, previous]
      end

      # Raises when the captured logger recorded any warning, error, or fatal message.
      #
      # @param logger [Asciidoctor::MemoryLogger] Captured memory logger.
      # @param prefix [String] Error prefix.
      #
      # @return [void]
      def verify_logger!(logger, prefix)
        problems = logger.messages.select { |msg| FAILURE_SEVERITIES.include?(msg[:severity]) }
        return if problems.empty?

        details = problems.map { |msg| "#{msg[:severity]}: #{msg[:message]}" }.join("\n")
        raise "#{prefix}:\n#{details}"
      end
    end
  end
end
