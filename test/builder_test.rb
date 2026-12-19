# frozen_string_literal: true

require_relative 'helper'

class BuilderTest < Minitest::Test
  include TestSupport

  CHAPTER_ONE = <<~ADOC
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

  def setup
    @tmp = Pathname(Dir.mktmpdir)
    @book_dir = scaffold_sample_book(@tmp / 'sample-book')
  end

  def teardown
    FileUtils.rm_rf(@tmp)
  end

  def test_published_html_includes_embedded_images_and_excludes_drafts
    code, _, err = run_cli('-C', @book_dir.to_s, 'build')
    html = (@book_dir / 'build' / 'book' / 'index.html').read(encoding: 'UTF-8')

    assert_equal 0, code, err
    assert_includes html, 'data:image/png;base64,'
    refute_includes html, 'Secret Draft'
  end

  def test_published_txt_formats_photos_and_songs_cleanly
    run_cli('-C', @book_dir.to_s, 'build')
    txt = (@book_dir / 'build' / 'book' / 'book.txt').read(encoding: 'UTF-8')

    assert_includes txt, '[Photo: A sunlit horizon over desert scrub.]'
    assert_includes txt, '[♪ Desert Song — The Drifters]'
    refute_includes txt, "\u200B"
  end

  def test_draft_build_includes_draft_chapter_and_epilogue
    code, _, err = run_cli('-C', @book_dir.to_s, 'build', '-D')
    html = (@book_dir / 'build' / 'book' / 'index.html').read(encoding: 'UTF-8')

    assert_equal 0, code, err
    assert_includes html, 'Secret Draft'
    assert_includes html, 'All right.'
  end

  def test_word_count_excludes_songs_and_matches_target
    code, out, err = run_cli('-C', @book_dir.to_s, 'words', '--target', '10')

    assert_equal 0, code, err
    assert_includes out, '8 chapter words + 2 epilogue words = 10 of 10'
    assert_includes out, 'On target.'
  end

  def test_status_and_proof_commands
    _, status_out, = run_cli('-C', @book_dir.to_s, 'status')
    code, _, err = run_cli('-C', @book_dir.to_s, 'proof')

    assert_equal 0, code, err
    assert_includes status_out, '1 published, 1 draft (2 total)'
    assert_path_exists @book_dir / 'build' / 'proof' / 'index.html'
  end

  def test_clean_removes_generated_outputs_and_preserves_data
    run_cli('-C', @book_dir.to_s, 'build')
    sentinel = write_data_sentinel(@book_dir)
    code, _, err = run_cli('-C', @book_dir.to_s, 'clean')

    assert_equal 0, code, err
    refute_path_exists @book_dir / 'build' / 'book'
    assert_path_exists sentinel
  end

  private

  def scaffold_sample_book(book_dir)
    run_cli('new', book_dir.to_s, '--title', 'Desert Notes', '--subtitle', 'For Free Spirits', '--byline', 'tjv')
    populate_book_assets(book_dir)
    populate_book_chapters(book_dir)
    book_dir
  end

  def populate_book_assets(book_dir)
    (book_dir / 'manuscript' / 'images' / 'cover.png').binwrite(TINY_PNG)
    (book_dir / 'manuscript' / 'images' / 'scene.png').binwrite(TINY_PNG)
    book_file = book_dir / 'manuscript' / 'book.adoc'
    book_file.write(book_file.read(encoding: 'UTF-8').sub(":book-byline: tjv\n", ":book-byline: tjv\n:front-cover-image: cover.png\n"))
  end

  def populate_book_chapters(book_dir)
    (book_dir / 'manuscript' / 'chapters' / '01.adoc').write(CHAPTER_ONE)
    (book_dir / 'manuscript' / 'chapters' / '02.adoc').write("// draft: true\n[#chapter-2]\n== Secret Draft\n\nNot published yet.\n")
    (book_dir / 'manuscript' / 'epilogue.adoc').write("// draft: true\n[#epilogue.epilogue]\n== Answer\n\nAll right.\n")
  end

  def write_data_sentinel(book_dir)
    (book_dir / 'build' / 'data').mkpath
    (book_dir / 'build' / 'data' / 'keep.txt').tap { |file| file.write("keep\n") }
  end
end
