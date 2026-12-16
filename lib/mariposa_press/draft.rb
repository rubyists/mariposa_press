# frozen_string_literal: true

module MariposaPress
  module Draft
    MARKER = %r{\A//\s*draft:\s*true\s*\z}i

    def self.draft?(path)
      return false unless File.file?(path.to_s)

      File.foreach(path.to_s, encoding: 'UTF-8').first(10).any? { |line| line.match?(MARKER) }
    end
  end
end
