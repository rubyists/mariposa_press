# frozen_string_literal: true

require 'minitest/autorun'
require 'pathname'
require 'tmpdir'
require 'mariposa_press'

class CoversTest < Minitest::Test
  def test_minimal_book
    covers = MariposaPress::Covers.new(title: 'Another Book')
    assert_includes covers.front, 'Another Book'
    refute_includes covers.front, 'byline'
    refute_includes covers.front, 'cover-subtitle'
    refute_includes covers.front, 'has-art'
    assert_nil covers.back
  end

  def test_draft_filtering_and_html_conversion
    Dir.mktmpdir do |dir|
      manuscript = Pathname(dir)
      (manuscript / 'book.adoc').write("= Ink & Paper\n:book-subtitle: A & B\n:book-byline: writer\n\n")
      (manuscript / 'back-cover.adoc').write(<<~ADOC)
        // draft: true
        [.tagline]
        A _line_.
      ADOC

      assert_nil MariposaPress::Covers.load(manuscript).back
      covers = MariposaPress::Covers.load(manuscript, include_drafts: true)
      html = Asciidoctor.convert([covers.front, covers.back].join("\n"), safe: :safe)
      assert_includes html, '<p>Ink &amp; Paper</p>'
      assert_includes html, '<p>A &amp; B</p>'
      assert_includes html, '<p>writer</p>'
      assert_includes html, '<em>line</em>'
      refute_includes html, '<h2'
    end
  end

  def test_cover_images
    Dir.mktmpdir do |dir|
      manuscript = Pathname(dir)
      (manuscript / 'book.adoc').write(<<~ADOC)
        = 500 Ramblings
        :front-cover-image: pv.jpg
        :back-cover-image: atl.jpg

      ADOC
      (manuscript / 'back-cover.adoc').write("[.tagline]\nA _line_.\n")
      covers = MariposaPress::Covers.load(manuscript)
      assert_includes covers.front, '[#front-cover.book-cover.has-art]'
      assert_includes covers.front, 'image::pv.jpg[""]'
      assert_includes covers.back, '[#back-cover.book-cover.has-art]'
      assert_includes covers.back, 'image::atl.jpg[""]'
    end
  end
end
