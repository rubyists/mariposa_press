# frozen_string_literal: true

module Rubyists
  module MariposaPress
    # Detects AsciiDoc files marked as drafts via a leading comment directive.
    module Draft
      # Leading comment marker denoting a draft AsciiDoc source file.
      MARKER = %r{\A//\s*draft:\s*true\s*\z}i

      # Reports whether the given file carries `// draft: true` in its first 10 lines.
      #
      # @param path [String, Pathname] Candidate file path.
      #
      # @return [Boolean]
      def self.draft?(path)
        return false unless File.file?(path.to_s)

        File.foreach(path.to_s, encoding: 'UTF-8').first(10).any? { |line| line.match?(MARKER) }
      end
    end
  end
end
