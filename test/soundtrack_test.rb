# frozen_string_literal: true

require_relative 'helper'

class SoundtrackTest < Minitest::Test
  include TestSupport

  Resolver = Rubyists::MariposaPress::SpotifyResolver

  CONFIG_YAML = <<~YAML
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

  def test_spotify_url_normalization
    assert_equal 'https://open.spotify.com/track/abc123', Resolver.normalize_url('https://open.spotify.com/intl-en/track/abc123?si=xyz')
    assert_equal 'https://open.spotify.com/track/xyz789', Resolver.normalize_url('https://open.spotify.com/wrapped/share/foo?track-id=xyz789')
    assert_nil Resolver.normalize_url('https://open.spotify.com/socialsession/123')
  end

  def test_embed_next_data_parsing
    html = '<script id="__NEXT_DATA__">{"props":{"pageProps":{"state":{"data":{"entity":' \
           '{"name":"Sunset Drive","artists":[{"name":"A. Singer"},{"name":"Guest"}]}}}}}}</script>'
    title, artist, = Resolver.parse_embed_next_data(html, 'track')

    assert_equal 'Sunset Drive', title
    assert_equal 'A. Singer, Guest', artist
  end

  def test_curated_soundtrack_tracks_senders_counts_and_masks
    with_soundtrack_book do |book_dir|
      code, _, err = run_cli('-C', book_dir.to_s, 'soundtrack')
      soundtrack = (book_dir / 'manuscript' / 'soundtrack.adoc').read(encoding: 'UTF-8')

      assert_equal 0, code, err
      assert_includes soundtrack, '(A & me · 2× · Ch. 1, 2)'
      assert_includes soundtrack, 'J&#46; Holiday'
    end
  end

  def test_curated_soundtrack_footer_and_artist_masking
    with_soundtrack_book do |book_dir|
      run_cli('-C', book_dir.to_s, 'soundtrack')
      soundtrack = (book_dir / 'manuscript' / 'soundtrack.adoc').read(encoding: 'UTF-8')

      assert_includes soundtrack, "\nalias\n"
      assert_includes soundtrack, 'All link:songs.html[3 song shares].'
    end
  end

  def test_soundtrack_archive_generation_and_dd_escaping
    with_soundtrack_book do |book_dir|
      run_cli('-C', book_dir.to_s, 'soundtrack')
      archive = (book_dir / 'reference' / 'soundtrack-archive.adoc').read(encoding: 'UTF-8')

      assert_includes archive, '= Soundtrack Archive'
      assert_includes archive, 'J&#46; Holiday'
      assert_includes archive, "\nalias\n"
    end
  end

  private

  def with_soundtrack_book
    Dir.mktmpdir { |dir| yield build_soundtrack_fixture(Pathname(dir)) }
  end

  def build_soundtrack_fixture(root)
    book_dir = root / 'book'
    [root / 'posts', book_dir / 'manuscript' / 'chapters', book_dir / 'build' / 'data'].each(&:mkpath)
    write_posts_and_config(root, book_dir)
    write_chapters_and_shares(book_dir)
    book_dir
  end

  def write_posts_and_config(root, book_dir)
    (root / 'posts' / '01.adoc').write("---\ntitle: \"One\"\ndate: \"2025-01-10T09:00:00Z\"\ndraft: false\n---\n")
    (root / 'posts' / '02.adoc').write("---\ntitle: \"Two\"\ndate: \"2025-02-10T09:00:00Z\"\ndraft: false\n---\n")
    (book_dir / 'mariposa.yml').write(CONFIG_YAML)
    (book_dir / 'manuscript' / 'chapters.yml').write("1: [1]\n2: [2]\n")
  end

  def write_chapters_and_shares(book_dir)
    write_song_chapter(book_dir / 'manuscript' / 'chapters' / '01.adoc', '1', 'Opening', 't1', 'Midnight', 'J. Holiday')
    write_song_chapter(book_dir / 'manuscript' / 'chapters' / '02.adoc', '2', 'Second', 't2', 'Solo', 'Real Name')
    (book_dir / 'build' / 'data' / 'spotify.txt').write(
      "1/12/25, 20:00 - Alice: https://open.spotify.com/track/t1?si=1\n" \
      "2/12/25, 21:00 - Bob: https://open.spotify.com/track/t1?si=2\n" \
      "2/15/25, 19:00 - Bob: https://open.spotify.com/track/t2?si=3\n",
    )
    write_spotify_cache(book_dir)
  end

  def write_song_chapter(path, num, heading, track_id, title, artist) # rubocop:disable Metrics/ParameterLists
    path.write("[#chapter-#{num}]\n== #{heading}\n\n[.song]\n--\nhttps://open.spotify.com/track/#{track_id}[_#{title}_] +\n#{artist}\n--\n")
  end

  def write_spotify_cache(book_dir)
    t1 = 'https://open.spotify.com/track/t1'
    t2 = 'https://open.spotify.com/track/t2'
    cache = {
      t1 => { 'type' => 'track', 'url' => t1, 'title' => 'Midnight', 'artist' => 'J. Holiday', 'status' => 200 },
      t2 => { 'type' => 'track', 'url' => t2, 'title' => 'Solo', 'artist' => 'Real Name', 'status' => 200 },
    }
    (book_dir / 'build' / 'data' / 'spotify-resolved.json').write(JSON.generate(cache))
  end
end
