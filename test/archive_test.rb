# frozen_string_literal: true

require 'base64'
require 'minitest/autorun'
require 'pathname'
require 'stringio'
require 'tmpdir'
require 'mariposa_press'

class ArchiveTest < Minitest::Test
  TINY_PNG = Base64.decode64(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='
  )

  def test_archive_index_auditor_and_companion_pages
    Dir.mktmpdir do |dir|
      root = Pathname(dir)
      posts_dir = root / 'posts'
      static_dir = root / 'static'
      book_dir = root / 'book'
      (posts_dir).mkpath
      (static_dir / 'images').mkpath
      (book_dir / 'manuscript' / 'chapters').mkpath
      (book_dir / 'manuscript' / 'images').mkpath
      (book_dir / 'reference').mkpath

      (static_dir / 'images' / 'post-two.png').binwrite(TINY_PNG)
      (book_dir / 'manuscript' / 'images' / 'scene.png').binwrite(TINY_PNG)

      (posts_dir / '01-first.adoc').write(<<~'ADOC')
        ---
        title: "First Entry"
        date: "2025-01-10T09:00:00Z"
        summary: "Opening note -- with 'quotes' and \"speech\"."
        draft: false
        ---
        = First Entry
      ADOC

      (posts_dir / '02-second.adoc').write(<<~ADOC)
        ---
        title: "Second #2 [Entry]"
        date: "2025-02-14T12:00:00Z"
        summary: "Matched by cover digest."
        cover: "images/post-two.png"
        draft: false
        ---
        = Second
      ADOC

      (posts_dir / '03-draft.adoc').write(<<~ADOC)
        ---
        title: "Hidden Draft"
        date: "2025-03-01T12:00:00Z"
        draft: true
        ---
      ADOC

      (book_dir / 'mariposa.yml').write(<<~YAML)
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

      (book_dir / 'reference' / 'extra.adoc').write("= Companion Page\n\nExtra details.\n")

      (book_dir / 'manuscript' / 'book.adoc').write(<<~ADOC)
        = Sample Book
        :book-subtitle: Subtitle
        :book-byline: author
        :doctype: book
        :lang: en
        :imagesdir: images
        :figure-caption!:

        include::chapters/01.adoc[]
      ADOC

      (book_dir / 'manuscript' / 'chapters.yml').write(<<~YAML)
        1: [1]
        2: [2]
      YAML

      (book_dir / 'manuscript' / 'chapters' / '01.adoc').write(<<~ADOC)
        [#chapter-1]
        == Start

        Hello world.

        image::scene.png["Matched cover."]
      ADOC

      (book_dir / 'manuscript' / 'chapters' / '02.adoc').write(<<~ADOC)
        // draft: true
        [#chapter-2]
        == Later

        Draft words.
      ADOC

      (book_dir / 'manuscript' / 'epilogue.adoc').write(<<~ADOC)
        // draft: true
        [#epilogue.epilogue]
        == End

        Done.
      ADOC

      out = StringIO.new
      err = StringIO.new

      assert_equal 0, MariposaPress::CLI.run(['-C', book_dir.to_s, 'build'], io: out, err: err), err.string
      assert (book_dir / 'manuscript' / 'index.adoc').file?
      assert (book_dir / 'build' / 'book' / 'index.html').file?
      assert (book_dir / 'build' / 'book' / 'extra.html').file?
      assert_includes out.string, 'OK: 2/2 published entries mapped'

      idx = (book_dir / 'manuscript' / 'index.adoc').read(encoding: 'UTF-8')
      assert_includes idx, '== The Entries'
      assert_includes idx, '[.rnum]#001# [.rtitle]#First Entry#'
      assert_includes idx, '[.rnum]#002# [.rtitle]#Second pass:[#]2 [Entrypass:[\]]# [.rsep]#·# [.rdate]#Feb 14, 2025# [.rtag]#(photograph)#::'
      refute_includes idx, 'Hidden Draft'
      refute_includes idx, 'You are reading it.'

      # Draft build renders chapter 2 + reveal entry into build/index.adoc
      out.reopen
      assert_equal 0, MariposaPress::CLI.run(['-C', book_dir.to_s, 'index', '-D'], io: out, err: err), err.string
      draft_idx = (book_dir / 'build' / 'index.adoc').read(encoding: 'UTF-8')
      assert_includes draft_idx, '=== Chapter 2 · Later'
      assert_includes draft_idx, '=== [.rnum]#3# [.rtitle]#Sample Book# [.rsep]#·# [.rdate]#Now#'
      assert_includes draft_idx, 'You are reading it.'

      # Standalone check passes
      out.reopen
      assert_equal 0, MariposaPress::CLI.run(['-C', book_dir.to_s, 'check'], io: out, err: err), err.string
      assert_includes out.string, 'OK: 2/2 published entries mapped'
    end
  end
end
