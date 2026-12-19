# frozen_string_literal: true

require 'base64'
require 'minitest/autorun'
require 'pathname'
require 'stringio'
require 'tmpdir'
require 'mariposa_press'

class BuilderTest < Minitest::Test
  TINY_PNG = Base64.decode64(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='
  )

  def test_scaffold_build_drafts_txt_words_and_proof
    Dir.mktmpdir do |dir|
      book_dir = Pathname(dir) / 'sample-book'
      out = StringIO.new
      err = StringIO.new

      assert_equal 0, MariposaPress::CLI.run(
        ['new', book_dir.to_s, '--title', 'Desert Notes', '--subtitle', 'For Free Spirits', '--byline', 'tjv'],
        io: out, err: err
      ), err.string

      (book_dir / 'manuscript' / 'images' / 'cover.png').binwrite(TINY_PNG)
      (book_dir / 'manuscript' / 'images' / 'scene.png').binwrite(TINY_PNG)

      book_adoc = (book_dir / 'manuscript' / 'book.adoc').read(encoding: 'UTF-8')
      (book_dir / 'manuscript' / 'book.adoc').write(
        book_adoc.sub(":book-byline: tjv\n", ":book-byline: tjv\n:front-cover-image: cover.png\n")
      )

      (book_dir / 'manuscript' / 'chapters' / '01.adoc').write(<<~ADOC)
        [#chapter-1]
        == First Light

        Morning arrived... quietly.

        image::scene.png["A sunlit horizon over desert scrub."]

        [source, rambling]
        ----
        Still here.
        ----

        [.song]
        --
        https://open.spotify.com/track/example[_Desert Song_] +
        The Drifters
        --
      ADOC

      (book_dir / 'manuscript' / 'chapters' / '02.adoc').write(<<~ADOC)
        // draft: true
        [#chapter-2]
        == Secret Draft

        Not published yet.
      ADOC

      (book_dir / 'manuscript' / 'epilogue.adoc').write(<<~ADOC)
        // draft: true
        [#epilogue.epilogue]
        == Answer

        All right.
      ADOC

      # Published build excludes draft chapter 2 and draft epilogue
      assert_equal 0, MariposaPress::CLI.run(['-C', book_dir.to_s, 'build'], io: out, err: err), err.string
      html = (book_dir / 'build' / 'book' / 'index.html').read(encoding: 'UTF-8')
      assert_includes html, 'Desert Notes'
      assert_includes html, 'First Light'
      assert_includes html, 'data:image/png;base64,'
      assert_includes html, 'book-cover has-art'
      refute_includes html, 'Secret Draft'

      txt = (book_dir / 'build' / 'book' / 'book.txt').read(encoding: 'UTF-8')
      assert_includes txt, '[Photo: A sunlit horizon over desert scrub.]'
      assert_includes txt, '[♪ Desert Song — The Drifters]'
      refute_includes txt, '[Photo: ]'
      refute_includes txt, "\u200B"
      refute_includes txt, 'Secret Draft'

      # Draft build includes chapter 2 and epilogue
      assert_equal 0, MariposaPress::CLI.run(['-C', book_dir.to_s, 'build', '-D'], io: out, err: err), err.string
      draft_html = (book_dir / 'build' / 'book' / 'index.html').read(encoding: 'UTF-8')
      assert_includes draft_html, 'Secret Draft'
      assert_includes draft_html, 'All right.'

      # Word count checks visible prose + rambling + epilogue (3 + 2 + 3 + 2 = 10)
      word_io = StringIO.new
      assert_equal 0, MariposaPress::CLI.run(['-C', book_dir.to_s, 'words', '--target', '10'], io: word_io, err: err), err.string
      assert_includes word_io.string, '8 chapter words + 2 epilogue words = 10 of 10'
      assert_includes word_io.string, 'On target.'

      # Status & proof
      status_io = StringIO.new
      assert_equal 0, MariposaPress::CLI.run(['-C', book_dir.to_s, 'status'], io: status_io, err: err), err.string
      assert_includes status_io.string, '1 published, 1 draft (2 total)'

      assert_equal 0, MariposaPress::CLI.run(['-C', book_dir.to_s, 'proof'], io: out, err: err), err.string
      assert (book_dir / 'build' / 'proof' / 'index.html').file?

      # Clean removes generated outputs without deleting user build/data/
      (book_dir / 'build' / 'data').mkpath
      sentinel = book_dir / 'build' / 'data' / 'keep.txt'
      sentinel.write("keep\n")
      assert_equal 0, MariposaPress::CLI.run(['-C', book_dir.to_s, 'clean'], io: out, err: err), err.string
      refute (book_dir / 'build' / 'book').exist?
      assert sentinel.file?
    end
  end
end
