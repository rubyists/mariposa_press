# frozen_string_literal: true

module Rubyists
  module MariposaPress
    # Immutable directory layout for a book project and its build outputs.
    Paths = Data.define(:root, :out_dir) do
      # Constructs a {Paths} instance from string or `Pathname` arguments.
      #
      # @param root [String, Pathname] Book root directory.
      # @param out_dir [String, Pathname, nil] Optional custom output directory.
      #
      # @return [Paths]
      def self.for(root = Dir.pwd, out_dir: nil)
        new(root: Pathname(root).expand_path, out_dir: out_dir ? Pathname(out_dir).expand_path : nil)
      end

      # Returns the gem's bundled reader assets directory.
      #
      # @return [Pathname]
      def self.assets_dir = Pathname(__dir__).parent.parent / 'assets'

      # @return [Pathname] Manuscript directory.
      def manuscript = root / 'manuscript'

      # @return [Pathname] Chapters directory.
      def chapters = manuscript / 'chapters'

      # @return [Pathname] Manuscript images directory.
      def images = manuscript / 'images'

      # @return [Pathname] Main book header file.
      def book = manuscript / 'book.adoc'

      # @return [Pathname] Optional frontispiece file.
      def frontispiece = manuscript / 'frontispiece.adoc'

      # @return [Pathname] Optional epilogue file.
      def epilogue = manuscript / 'epilogue.adoc'

      # @return [Pathname] Optional curated soundtrack appendix file.
      def soundtrack = manuscript / 'soundtrack.adoc'

      # @return [Pathname] Optional back cover file.
      def back_cover = manuscript / 'back-cover.adoc'

      # @return [Pathname] Working build directory.
      def build = root / 'build'

      # @return [Pathname] Final compiled book output directory.
      def book_out = out_dir || (build / 'book')

      # @return [Pathname] Final typographic proof output directory.
      def proof_out = out_dir || (build / 'proof')
    end
  end
end
