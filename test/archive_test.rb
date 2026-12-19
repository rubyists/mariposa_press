# frozen_string_literal: true

require_relative 'helper'

class ArchiveTest < Minitest::Test
  include TestSupport

  POST_ONE = "---\ntitle: \"First Entry\"\ndate: \"2025-01-10T09:00:00Z\"\n" \
             "summary: \"Opening note -- with 'quotes' and \\\"speech\\\".\"\ndraft: false\n---\n= First Entry\n"

  POST_TWO = "---\ntitle: \"Second #2 [Entry]\"\ndate: \"2025-02-14T12:00:00Z\"\n" \
             "summary: \"Matched by cover digest.\"\ncover: \"images/post-two.png\"\ndraft: false\n---\n= Second\n"

  CONFIG_YAML = <<~YAML
    words_target: 10
    pages:
      - source: reference/extra.adoc
        output: extra.html
    archive:
      posts_dir: ../posts
      static_dir: ../static
      chapter_map: manuscript/chapters.yml
      index_output: manuscript/index.adoc
      draft_index_output: build/index.adoc
      heading: The Entries
      section_id: the-entries
      item_label: entry
      item_plural: entries
      goal: 3
      reveal:
        title: Sample Book
        date: Now
        summary: You are reading it.
  YAML

  def setup
    @tmp = Pathname(Dir.mktmpdir)
    @book_dir = setup_archive_fixture(@tmp)
  end

  def teardown
    FileUtils.rm_rf(@tmp)
  end

  def test_build_generates_index_companion_pages_and_passes_audit
    code, out, err = run_cli('-C', @book_dir.to_s, 'build')

    assert_equal 0, code, err
    assert_path_exists @book_dir / 'build' / 'book' / 'extra.html'
    assert_includes out, 'OK: 2/2 published entries mapped'
  end

  def test_published_index_escapes_titles_and_matches_photograph_digests
    run_cli('-C', @book_dir.to_s, 'build')
    idx = (@book_dir / 'manuscript' / 'index.adoc').read(encoding: 'UTF-8')
    expected = '[.rnum]#002# [.rtitle]#Second pass:[#]2 [Entrypass:[\]]# [.rsep]#·# [.rdate]#Feb 14, 2025# [.rtag]#(photograph)#::'

    assert_includes idx, expected
    refute_includes idx, 'Hidden Draft'
    refute_includes idx, 'You are reading it.'
  end

  def test_draft_index_renders_draft_chapters_and_reveal_entry
    code, _, err = run_cli('-C', @book_dir.to_s, 'index', '-D')
    draft_idx = (@book_dir / 'build' / 'index.adoc').read(encoding: 'UTF-8')

    assert_equal 0, code, err
    assert_includes draft_idx, '=== [.rnum]#3# [.rtitle]#Sample Book# [.rsep]#·# [.rdate]#Now#'
    assert_includes draft_idx, 'You are reading it.'
  end

  def test_standalone_check_passes_after_index_generation
    run_cli('-C', @book_dir.to_s, 'index')
    code, out, err = run_cli('-C', @book_dir.to_s, 'check')

    assert_equal 0, code, err
    assert_includes out, 'OK: 2/2 published entries mapped'
  end

  private

  def setup_archive_fixture(root)
    book_dir = root / 'book'
    dirs = [root / 'posts', root / 'static' / 'images', book_dir / 'manuscript' / 'chapters',
      book_dir / 'manuscript' / 'images', book_dir / 'reference']
    dirs.each(&:mkpath)
    write_posts_and_images(root, book_dir)
    write_book_files(book_dir)
    book_dir
  end

  def write_posts_and_images(root, book_dir)
    (root / 'static' / 'images' / 'post-two.png').binwrite(TINY_PNG)
    (book_dir / 'manuscript' / 'images' / 'scene.png').binwrite(TINY_PNG)
    (root / 'posts' / '01-first.adoc').write(POST_ONE)
    (root / 'posts' / '02-second.adoc').write(POST_TWO)
    (root / 'posts' / '03-draft.adoc').write("---\ntitle: \"Hidden Draft\"\ndate: \"2025-03-01T12:00:00Z\"\ndraft: true\n---\n")
  end

  def write_book_files(book_dir)
    (book_dir / 'mariposa.yml').write(CONFIG_YAML)
    (book_dir / 'reference' / 'extra.adoc').write("= Companion Page\n\nExtra details.\n")
    (book_dir / 'manuscript' / 'book.adoc').write("= Sample Book\n:doctype: book\n:imagesdir: images\n\ninclude::chapters/01.adoc[]\n")
    (book_dir / 'manuscript' / 'chapters.yml').write("1: [1]\n2: [2]\n")
    write_chapters(book_dir)
  end

  def write_chapters(book_dir)
    (book_dir / 'manuscript' / 'chapters' / '01.adoc').write("[#chapter-1]\n== Start\n\nHello.\n\nimage::scene.png[\"Matched.\"]\n")
    (book_dir / 'manuscript' / 'chapters' / '02.adoc').write("// draft: true\n[#chapter-2]\n== Later\n\nDraft.\n")
    (book_dir / 'manuscript' / 'epilogue.adoc').write("// draft: true\n[#epilogue.epilogue]\n== End\n\nDone.\n")
  end
end
