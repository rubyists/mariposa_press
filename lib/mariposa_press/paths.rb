# frozen_string_literal: true

require 'pathname'

module MariposaPress
  Paths = Data.define(:root, :out_dir) do
    def self.for(root = Dir.pwd, out_dir: nil)
      new(root: Pathname(root).expand_path, out_dir: out_dir ? Pathname(out_dir).expand_path : nil)
    end

    def manuscript   = root / 'manuscript'
    def chapters     = manuscript / 'chapters'
    def images       = manuscript / 'images'
    def book         = manuscript / 'book.adoc'
    def frontispiece = manuscript / 'frontispiece.adoc'
    def epilogue     = manuscript / 'epilogue.adoc'
    def soundtrack   = manuscript / 'soundtrack.adoc'
    def back_cover   = manuscript / 'back-cover.adoc'
    def build        = root / 'build'
    def book_out     = out_dir || (build / 'book')
    def proof_out    = out_dir || (build / 'proof')

    def self.assets_dir
      Pathname(__dir__).parent.parent / 'assets'
    end
  end
end
