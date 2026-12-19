# frozen_string_literal: true

require_relative 'helper'

class CoversTest < Minitest::Test
  Covers = Rubyists::MariposaPress::Covers

  def test_minimal_book_front_cover
    covers = Covers.new(title: 'Another Book')

    assert_includes covers.front, 'Another Book'
    refute_includes covers.front, 'byline'
    refute_includes covers.front, 'has-art'
  end

  def test_minimal_book_has_no_back_cover
    covers = Covers.new(title: 'Another Book')

    refute_includes covers.front, 'cover-subtitle'
    assert_nil covers.back
  end

  def test_draft_back_cover_filtered_by_default
    with_sample_manuscript do |manuscript|
      assert_nil Covers.load(manuscript).back
      refute_nil Covers.load(manuscript, include_drafts: true).back
    end
  end

  def test_html_conversion_escapes_and_renders_markup
    with_sample_manuscript do |manuscript|
      covers = Covers.load(manuscript, include_drafts: true)
      html = Asciidoctor.convert([covers.front, covers.back].join("\n"), safe: :safe)

      assert_includes html, '<p>Ink &amp; Paper</p>'
      assert_includes html, '<em>line</em>'
      refute_includes html, '<h2'
    end
  end

  def test_subtitle_subtext_renders_on_its_own_block
    Dir.mktmpdir do |dir|
      manuscript = Pathname(dir)
      (manuscript / 'book.adoc').write("= Desert Notes\n:book-subtitle: For Free Spirits\n:book-subtitle-subtext: (and Night Owls)\n\n")
      covers = Covers.load(manuscript)

      assert_includes covers.front, "[.cover-subtitle]\nFor Free Spirits\n\n[.cover-subtitle-subtext]\n(and Night Owls)"
      refute_includes Covers.new(title: 'Plain').front, 'cover-subtitle-subtext'
    end
  end

  def test_full_bleed_cover_images
    Dir.mktmpdir do |dir|
      manuscript = write_image_manuscript(Pathname(dir))
      covers = Covers.load(manuscript)

      assert_includes covers.front, '[#front-cover.book-cover.has-art]'
      assert_includes covers.front, 'image::pv.jpg[""]'
      assert_includes covers.back, 'image::atl.jpg[""]'
    end
  end

  private

  def with_sample_manuscript
    Dir.mktmpdir do |dir|
      manuscript = Pathname(dir)
      (manuscript / 'book.adoc').write("= Ink & Paper\n:book-subtitle: A & B\n:book-byline: writer\n\n")
      (manuscript / 'back-cover.adoc').write("// draft: true\n[.tagline]\nA _line_.\n")
      yield manuscript
    end
  end

  def write_image_manuscript(manuscript)
    (manuscript / 'book.adoc').write("= Sample Title\n:front-cover-image: pv.jpg\n:back-cover-image: atl.jpg\n\n")
    (manuscript / 'back-cover.adoc').write("[.tagline]\nA _line_.\n")
    manuscript
  end
end
