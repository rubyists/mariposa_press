# frozen_string_literal: true

module Rubyists
  module MariposaPress
    # Soundtrack share parsing, chapter card extraction, and AsciiDoc rendering.
    module Soundtrack
      # Immutable record of a single shared Spotify link from a chat log.
      Share = Data.define(:date, :sender, :url, :type, :title, :artist)

      # Immutable record of a curated `[.song]` card enriched with share history.
      Card = Data.define(:chapter, :url, :title, :artist, :date, :sender, :share_count, :chapters_shared)

      # Immutable date window assigning shares to a manuscript chapter.
      Window = Data.define(:chapter, :start_date, :end_date, :window_end)

      module_function

      # Builds a normalized alphanumeric lookup key from a song's title and artist.
      #
      # @param title [#to_s] Song title.
      # @param artist [#to_s] Artist name.
      #
      # @return [Array<String>]
      def song_key(title, artist)
        [title.to_s.downcase.gsub(/[^a-z0-9]+/, ''), artist.to_s.downcase.gsub(/[^a-z0-9]+/, '')]
      end

      # Finds the chapter number whose date window covers `date`.
      #
      # @param date [Date] Share date.
      # @param windows [Array<Window>] Chronologically sorted chapter windows.
      #
      # @return [Integer]
      def chapter_number_for(date, windows) = chapter_for(date, windows).number

      # Finds the chapter whose date window covers `date`.
      #
      # @param date [Date] Share date.
      # @param windows [Array<Window>] Chronologically sorted chapter windows.
      #
      # @return [Archive::Chapter]
      def chapter_for(date, windows)
        index = windows.rindex { |window| window.start_date <= date }
        (index ? windows[index] : windows.first).chapter
      end
    end
  end
end
