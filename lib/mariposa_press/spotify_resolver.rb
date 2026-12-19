# frozen_string_literal: true

require 'cgi'
require 'json'
require 'net/http'
require 'pathname'
require 'uri'

module MariposaPress
  # Resolves Spotify track/album/playlist/artist URLs from a share log into a local JSON cache.
  class SpotifyResolver
    USER_AGENT = 'Ruby/NetHTTP'
    THREADS = 6
    FLUSH_EVERY = 50
    URL_RE = %r{https?://(?:open\.spotify\.com|spotify\.link)/\S+}
    CAPTCHA_PATTERN = /verify you are human|cf-turnstile|challenges\.cloudflare|g-recaptcha|hcaptcha|are you a robot|access denied/i
    NEXT_DATA_RE = %r{<script[^>]+id=["']__NEXT_DATA__["'][^>]*>(.*?)</script>}m

    def self.normalize_url(url)
      return nil if url.to_s.include?('/socialsession/')

      if url =~ %r{\Ahttps?://open\.spotify\.com/(?:intl-[a-z0-9-]+/)?(?:embed/)?(track|album|playlist|artist)/([A-Za-z0-9]+)}
        return "https://open.spotify.com/#{Regexp.last_match(1)}/#{Regexp.last_match(2)}"
      end

      if url =~ %r{\Ahttps?://open\.spotify\.com/wrapped/share/} && url =~ /[?&]track-id=([A-Za-z0-9]+)/
        return "https://open.spotify.com/track/#{Regexp.last_match(1)}"
      end

      if url =~ %r{\Ahttps?://spotify\.link/([A-Za-z0-9]+)}
        return "https://spotify.link/#{Regexp.last_match(1)}"
      end

      nil
    end

    def self.parse_embed_next_data(html, type)
      m = html.match(NEXT_DATA_RE)
      return [nil, nil, nil] unless m

      json = JSON.parse(m[1])
      entity = json.dig('props', 'pageProps', 'state', 'data', 'entity')
      return [nil, nil, json] unless entity.is_a?(Hash)

      title = entity['name'] || entity['title']
      artists = Array(entity['artists']).filter_map { |a| a.is_a?(Hash) ? a['name'] : nil }.uniq
      artist = if type == 'artist'
                 nil
               elsif artists.any?
                 artists.join(', ')
               elsif entity['subtitle'] && !entity['subtitle'].to_s.strip.empty?
                 entity['subtitle'].to_s.strip
               end
      [title, artist, entity]
    rescue JSON::ParserError
      [nil, nil, nil]
    end

    def self.for_project(config:, source: nil, cache: nil, io: $stdout)
      sc = config.soundtrack || {}
      src = source ? Pathname(source).expand_path : config.resolve_path(sc.fetch('source', 'build/data/spotify.txt'))
      cch = cache ? Pathname(cache).expand_path : config.resolve_path(sc.fetch('cache', 'build/data/spotify-resolved.json'))
      new(source: src, cache: cch, io: io)
    end

    def initialize(source:, cache:, io: $stdout)
      @source = Pathname(source)
      @cache = Pathname(cache)
      @io = io
    end

    def extract_urls
      raise "Spotify share log not found: #{@source}" unless @source.file?

      urls = []
      File.foreach(@source, encoding: 'UTF-8', chomp: true) do |line|
        line.scan(URL_RE) do |raw|
          cleaned = raw.sub(/[.,)\]>'"]+$/, '')
          canonical = self.class.normalize_url(cleaned)
          urls << canonical if canonical
        end
      end
      urls.uniq
    end

    def run(probe: false)
      urls = extract_urls
      if probe
        raise 'No Spotify URLs found in source file.' if urls.empty?

        resolve_one(urls.first, probe: true)
        return
      end

      cache = load_cache
      pending = urls.reject { |u| resolved?(cache[u]) }
      @io.puts "Total unique URLs: #{urls.size} (#{urls.size - pending.size} cached, #{pending.size} to fetch)"
      return if pending.empty?

      queue = Queue.new
      pending.each { |u| queue << u }

      mutex = Mutex.new
      done = 0
      captcha_error = nil

      workers = Array.new([THREADS, pending.size].min) do
        Thread.new do
          while !captcha_error
            url = begin
              queue.pop(true)
            rescue ThreadError
              break
            end

            entry = resolve_one(url)
            mutex.synchronize do
              cache[url] = entry
              cache[entry['url']] = entry if entry['url'] && entry['url'] != url
              done += 1
              if (done % FLUSH_EVERY).zero? || done == pending.size
                save_cache(cache)
                @io.puts "Progress: #{done}/#{pending.size}"
              end
            end
          end
        rescue StandardError => e
          if e.message.include?('CAPTCHA')
            mutex.synchronize { captcha_error ||= e }
          else
            mutex.synchronize do
              cache[url] = { 'url' => url, 'status' => "error: #{e.class}: #{e.message}" } if url
              done += 1
            end
          end
        end
      end

      workers.each(&:join)
      save_cache(cache)
      raise captcha_error if captcha_error

      ok = urls.count { |u| resolved?(cache[u]) }
      partial = urls.count { |u| cache[u]&.dig('status') == 200 && !cache[u]['title'].to_s.empty? && !resolved?(cache[u]) }
      failed = urls.size - ok - partial
      @io.puts "Done. Resolved: #{ok}/#{urls.size}, title-only: #{partial}, failed: #{failed}"
      return unless partial.positive? || failed.positive?

      @io.puts 'Unresolved or partial URLs:'
      urls.each do |u|
        next if resolved?(cache[u])

        @io.puts "  #{u} => #{cache[u].inspect}"
      end
    end

    def resolve_one(url, probe: false)
      canonical = url
      if url.start_with?('https://spotify.link/')
        res, final_url = fetch_with_retry(url)
        if res.is_a?(Exception)
          raise "Probe failed: #{res.class}: #{res.message}" if probe

          return { 'url' => url, 'status' => "error: #{res.class}: #{res.message}" }
        end
        canonical = self.class.normalize_url(final_url) || url
      end

      type, id = canonical.match(%r{open\.spotify\.com/(track|album|playlist|artist)/([A-Za-z0-9]+)})&.captures
      unless type && id
        return { 'type' => 'unknown', 'url' => canonical, 'title' => nil, 'artist' => nil, 'status' => 'error: unrecognized url' }
      end

      title = nil
      artist = nil
      status = nil
      embed_entity = nil

      embed_url = "https://open.spotify.com/embed/#{type}/#{id}"
      embed_res, = fetch_with_retry(embed_url)
      if embed_res.is_a?(Exception)
        raise "Probe failed: #{embed_res.class}: #{embed_res.message}" if probe

        return { 'type' => type, 'url' => canonical, 'status' => "error: #{embed_res.class}: #{embed_res.message}" }
      end

      if embed_res
        status = embed_res.code.to_i
        embed_body = embed_res.body.to_s.force_encoding('UTF-8').scrub
        title, artist, embed_entity = self.class.parse_embed_next_data(embed_body, type)
        check_captcha!(embed_body, page_title(embed_body), embed_res.code, embed_url) if title.to_s.empty?
      end

      og_debug = nil
      needs_artist = %w[track album].include?(type) && artist.to_s.empty?
      if title.to_s.empty? || needs_artist
        og_res, = fetch_with_retry(canonical)
        if og_res.is_a?(Net::HTTPResponse)
          status = og_res.code.to_i if status.nil? || status != 200
          og_body = og_res.body.to_s.force_encoding('UTF-8').scrub
          og_title = meta_content(og_body, 'og:title')
          og_desc = meta_content(og_body, 'og:description')
          musician_desc = meta_content(og_body, 'music:musician_description')
          html_title = page_title(og_body)
          og_debug = { html_title: html_title, og_title: og_title, og_desc: og_desc, musician_desc: musician_desc }

          check_captcha!(og_body, html_title, og_res.code, canonical) if og_title.to_s.empty? && title.to_s.empty?

          title = og_title if title.to_s.empty? && !og_title.to_s.empty?
          if artist.to_s.empty?
            artist = parse_artist(type: type, og_desc: og_desc, html_title: html_title, musician_desc: musician_desc)
          end
        end
      end

      oembed = nil
      if probe || title.to_s.empty?
        oembed = fetch_oembed(canonical)
        if oembed
          title = oembed['title'] if title.to_s.empty?
          artist = oembed['author_name'] if artist.to_s.empty? && oembed['author_name'] && type != 'artist'
        end
      end

      entry = {
        'type' => type,
        'url' => canonical,
        'title' => title,
        'artist' => artist,
        'status' => status || 200
      }
      entry['source_url'] = url if canonical != url

      if probe
        @io.puts "URL: #{url}"
        @io.puts "Canonical: #{canonical}"
        @io.puts "Embed URL: #{embed_url} (HTTP #{status})"
        @io.puts "Embed entity keys: #{embed_entity.is_a?(Hash) ? embed_entity.keys.inspect : embed_entity.class}"
        @io.puts "OG fallback: #{og_debug.inspect}" if og_debug
        @io.puts "oEmbed title: #{oembed&.dig('title').inspect}"
        @io.puts "Parsed entry: #{JSON.pretty_generate(entry)}"
      end

      entry
    end

    private

    def fetch_http(url, max_redirects: 5)
      current = url
      max_redirects.times do
        uri = URI.parse(current)
        response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https',
                                   open_timeout: 10, read_timeout: 15) do |http|
          req = Net::HTTP::Get.new(uri)
          req['User-Agent'] = USER_AGENT
          req['Accept'] = 'text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8'
          req['Accept-Language'] = 'en-US,en;q=0.9'
          http.request(req)
        end

        case response
        when Net::HTTPRedirection
          location = response['location']
          return [response, current] unless location

          current = URI.join(current, location).to_s
        else
          return [response, current]
        end
      end
      [nil, current]
    end

    def fetch_with_retry(url)
      delays = [2, 5, 10]
      attempts = 0
      loop do
        attempts += 1
        begin
          response, final_url = fetch_http(url)
          return [response, final_url] unless response

          code = response.code.to_i
          if (code == 429 || code >= 500) && attempts <= delays.size
            wait = response['retry-after']&.to_i
            sleep(wait && wait.positive? ? [wait, 30].min : delays[attempts - 1])
            next
          end
          return [response, final_url]
        rescue SocketError, Errno::ENETUNREACH, Errno::EHOSTUNREACH, Errno::ECONNREFUSED, Errno::EPERM, Errno::EACCES => e
          return [e, url]
        rescue StandardError => e
          return [e, url] if attempts > delays.size

          sleep(delays[attempts - 1])
        end
      end
    end

    def meta_content(html, key)
      patterns = [
        /<meta[^>]+(?:property|name)=["']#{Regexp.escape(key)}["'][^>]+content=["']([^"']*)["']/i,
        /<meta[^>]+content=["']([^"']*)["'][^>]+(?:property|name)=["']#{Regexp.escape(key)}["']/i
      ]
      patterns.each do |re|
        m = html.match(re)
        return CGI.unescapeHTML(m[1]).strip if m
      end
      nil
    end

    def page_title(html)
      m = html.match(%r{<title[^>]*>(.*?)</title>}im)
      m ? CGI.unescapeHTML(m[1]).gsub(/\s+/, ' ').strip : nil
    end

    def parse_artist(type:, og_desc:, html_title:, musician_desc:)
      return nil if type == 'artist'
      return musician_desc if musician_desc && !musician_desc.empty?

      if og_desc && !og_desc.empty?
        cleaned = og_desc.sub(/\AListen to .*? on Spotify\.\s*/i, '').strip
        if cleaned.include?('·')
          first = cleaned.split(/\s*·\s*/).first&.strip
          if first && !first.empty? && !first.match?(/\A(Song|Track|Album|Single|EP|Playlist|Artist|Podcast)\z/i)
            return first
          end
        end
        return Regexp.last_match(1).strip if type == 'playlist' && cleaned =~ /\APlaylist\s*·\s*([^·]+)/i
      end

      if html_title =~ /\A.+?\s+-\s+(?:song(?: and lyrics)?|single|album|ep|playlist)\s+by\s+(.+?)\s*\|\s*Spotify\z/i
        return Regexp.last_match(1).strip
      end

      nil
    end

    def fetch_oembed(url)
      oembed_url = "https://open.spotify.com/oembed?url=#{URI.encode_www_form_component(url)}"
      res, = fetch_with_retry(oembed_url)
      return nil unless res.is_a?(Net::HTTPSuccess)

      JSON.parse(res.body)
    rescue StandardError
      nil
    end

    def check_captcha!(body, html_title, code, url)
      if body.match?(CAPTCHA_PATTERN) || html_title.to_s.match?(/captcha|robot|access denied/i) ||
         %w[403 429].include?(code.to_s)
        raise "CAPTCHA / anti-bot gate encountered on #{url} (HTTP #{code}, title=#{html_title.inspect})"
      end
    end

    def resolved?(entry)
      return false unless entry.is_a?(Hash) && entry['status'] == 200
      return false if entry['title'].to_s.empty?

      entry['type'] == 'track' ? !entry['artist'].to_s.empty? : true
    end

    def load_cache
      return {} unless @cache.file?

      JSON.parse(@cache.read(encoding: 'UTF-8'))
    end

    def save_cache(cache)
      @cache.dirname.mkpath
      tmp = Pathname("#{@cache}.tmp")
      tmp.write("#{JSON.pretty_generate(cache.sort.to_h)}\n", encoding: 'UTF-8')
      tmp.rename(@cache)
    end
  end
end
