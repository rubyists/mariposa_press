# frozen_string_literal: true

require 'json'
require 'minitest/autorun'
require 'pathname'
require 'stringio'
require 'tmpdir'
require 'mariposa_press'

class SoundtrackTest < Minitest::Test
  def test_spotify_normalize_and_embed_parser
    assert_equal(
      'https://open.spotify.com/track/abc123',
      MariposaPress::SpotifyResolver.normalize_url('https://open.spotify.com/intl-en/track/abc123?si=xyz')
    )
    assert_equal(
      'https://open.spotify.com/track/xyz789',
      MariposaPress::SpotifyResolver.normalize_url('https://open.spotify.com/wrapped/share/foo?track-id=xyz789')
    )
    assert_nil MariposaPress::SpotifyResolver.normalize_url('https://open.spotify.com/socialsession/123')

    html = <<~HTML
      <script id="__NEXT_DATA__" type="application/json">
        {"props":{"pageProps":{"state":{"data":{"entity":{"name":"Sunset Drive","artists":[{"name":"A. Singer"},{"name":"Guest"}]}}}}}}
      </script>
    HTML
    title, artist, = MariposaPress::SpotifyResolver.parse_embed_next_data(html, 'track')
    assert_equal 'Sunset Drive', title
    assert_equal 'A. Singer, Guest', artist
  end

  def test_soundtrack_generation_and_dd_escaping
    Dir.mktmpdir do |dir|
      root = Pathname(dir)
      posts_dir = root / 'posts'
      book_dir = root / 'book'
      posts_dir.mkpath
      (book_dir / 'manuscript' / 'chapters').mkpath
      (book_dir / 'build' / 'data').mkpath

      (posts_dir / '01.adoc').write("---\ntitle: \"One\"\ndate: \"2025-01-10T09:00:00Z\"\ndraft: false\n---\n")
      (posts_dir / '02.adoc').write("---\ntitle: \"Two\"\ndate: \"2025-02-10T09:00:00Z\"\ndraft: false\n---\n")

      (book_dir / 'mariposa.yml').write(<<~YAML)
        archive:
          posts_dir: ../posts
          chapter_map: manuscript/chapters.yml
        soundtrack:
          source: build/data/spotify.txt
          cache: build/data/spotify-resolved.json
          output: manuscript/soundtrack.adoc
          archive_output: reference/soundtrack-archive.adoc
          min_chapter: 1
          curated_heading: The Songs
          curated_intro: Curated tracks.
          curated_footer: "All link:%<link>s[%<total>d song shares]."
          archive_link: songs.html
          senders:
            Alice: A
            Bob: me
          artist_masks:
            Real Name: alias
      YAML

      (book_dir / 'manuscript' / 'chapters.yml').write("1: [1]\n2: [2]\n")

      (book_dir / 'manuscript' / 'chapters' / '01.adoc').write(<<~ADOC)
        [#chapter-1]
        == Opening

        [.song]
        --
        https://open.spotify.com/track/t1[_Midnight_] +
        J. Holiday
        --
      ADOC

      (book_dir / 'manuscript' / 'chapters' / '02.adoc').write(<<~ADOC)
        [#chapter-2]
        == Second

        [.song]
        --
        https://open.spotify.com/track/t2[_Solo_] +
        Real Name
        --
      ADOC

      (book_dir / 'build' / 'data' / 'spotify.txt').write(<<~TXT)
        1/12/25, 20:00 - Alice: https://open.spotify.com/track/t1?si=1
        2/12/25, 21:00 - Bob: https://open.spotify.com/track/t1?si=2
        2/15/25, 19:00 - Bob: https://open.spotify.com/track/t2?si=3
      TXT

      (book_dir / 'build' / 'data' / 'spotify-resolved.json').write(JSON.generate({
        'https://open.spotify.com/track/t1' => { 'type' => 'track', 'url' => 'https://open.spotify.com/track/t1', 'title' => 'Midnight', 'artist' => 'J. Holiday', 'status' => 200 },
        'https://open.spotify.com/track/t2' => { 'type' => 'track', 'url' => 'https://open.spotify.com/track/t2', 'title' => 'Solo', 'artist' => 'Real Name', 'status' => 200 }
      }))

      out = StringIO.new
      err = StringIO.new
      assert_equal 0, MariposaPress::CLI.run(['-C', book_dir.to_s, 'soundtrack'], io: out, err: err), err.string

      soundtrack = (book_dir / 'manuscript' / 'soundtrack.adoc').read(encoding: 'UTF-8')
      assert_includes soundtrack, '== The Songs'
      assert_includes soundtrack, '(A & me · 2× · Ch. 1, 2)'
      assert_includes soundtrack, 'J&#46; Holiday'
      assert_includes soundtrack, "\nalias\n"
      assert_includes soundtrack, 'All link:songs.html[3 song shares].'

      archive = (book_dir / 'reference' / 'soundtrack-archive.adoc').read(encoding: 'UTF-8')
      assert_includes archive, '= Soundtrack Archive'
      assert_includes archive, 'J&#46; Holiday'
      assert_includes archive, "\nalias\n"
    end
  end
end
