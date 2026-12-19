# frozen_string_literal: true

require 'json'
require 'net/http'
require 'uri'

module Rubyists
  module MariposaPress
    module Spotify
      # Stdlib `Net::HTTP` client with redirect following, backoff retries, and anti-bot checks.
      class HttpClient
        # User-Agent sent on Spotify metadata requests.
        USER_AGENT = 'Ruby/NetHTTP'

        # Retry backoff intervals in seconds for transient 429/5xx responses.
        RETRY_DELAYS = [2, 5, 10].freeze

        # Network exceptions that fail fast without retrying.
        FATAL_NETWORK_ERRORS = [
          SocketError,
          Errno::ENETUNREACH,
          Errno::EHOSTUNREACH,
          Errno::ECONNREFUSED,
          Errno::EPERM,
          Errno::EACCES,
        ].freeze

        # Body signature indicating an anti-bot or CAPTCHA challenge page.
        CAPTCHA_PATTERN = /verify you are human|cf-turnstile|challenges\.cloudflare|g-recaptcha|hcaptcha|are you a robot|access denied/i

        # Fetches `url` with bounded retry/backoff on 429, 5xx, and transient network errors.
        #
        # @param url [String] Target HTTP(S) URL.
        #
        # @return [Array(Net::HTTPResponse, String), Array(Exception, String)]
        def fetch_with_retry(url)
          RETRY_DELAYS.each_with_index do |delay, index|
            response, final_url = attempt_fetch(url)
            return [response, final_url] unless retryable?(response)

            sleep(retry_wait(response, delay))
            return attempt_fetch(url) if index == RETRY_DELAYS.size - 1
          end
        end

        # Fetches Spotify's public oEmbed JSON payload for `url`, or returns `nil` on failure.
        #
        # @param url [String] Canonical Spotify URL.
        #
        # @return [Hash, nil]
        def fetch_oembed(url)
          endpoint = "https://open.spotify.com/oembed?url=#{URI.encode_www_form_component(url)}"
          res, = fetch_with_retry(endpoint)
          JSON.parse(res.body) if res.is_a?(Net::HTTPSuccess)
        rescue StandardError
          nil
        end

        # Raises when a response looks like a CAPTCHA or anti-bot gate.
        #
        # @param body [String] Response body text.
        # @param html_title [String, nil] Parsed `<title>` string.
        # @param code [String, Integer] HTTP status code.
        # @param url [String] Requested URL.
        #
        # @return [void]
        def check_captcha!(body, html_title, code, url)
          return unless captcha_response?(body, html_title, code)

          raise "CAPTCHA / anti-bot gate encountered on #{url} (HTTP #{code}, title=#{html_title.inspect})"
        end

        private

        # Executes a single redirect-following fetch and wraps errors cleanly.
        #
        # @param url [String] Target URL.
        #
        # @return [Array(Net::HTTPResponse, String), Array(Exception, String)]
        def attempt_fetch(url)
          fetch_following_redirects(url)
        rescue *FATAL_NETWORK_ERRORS, StandardError => e
          [e, url]
        end

        # Follows up to `max_redirects` HTTP redirects and returns `[response, final_url]`.
        #
        # @param url [String] Initial URL.
        # @param max_redirects [Integer] Redirect limit.
        #
        # @return [Array(Net::HTTPResponse, String)]
        def fetch_following_redirects(url, max_redirects: 5)
          current = url
          max_redirects.times do
            response = perform_get(current)
            return [response, current] unless response.is_a?(Net::HTTPRedirection) && response['location']

            current = URI.join(current, response['location']).to_s
          end
          [nil, current]
        end

        # Issues a single `Net::HTTP::Get` request with timeouts and browser-safe headers.
        #
        # @param url [String] Request URL.
        #
        # @return [Net::HTTPResponse]
        def perform_get(url)
          uri = URI.parse(url)
          Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == 'https', open_timeout: 10, read_timeout: 15) do |http|
            http.request(build_request(uri))
          end
        end

        # Builds an HTTP GET request with standard headers.
        #
        # @param uri [URI] Target URI.
        #
        # @return [Net::HTTP::Get]
        def build_request(uri)
          Net::HTTP::Get.new(uri).tap do |req|
            req['User-Agent'] = USER_AGENT
            req['Accept'] = 'text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8'
            req['Accept-Language'] = 'en-US,en;q=0.9'
          end
        end

        # Reports whether a fetch response or exception should be retried.
        #
        # @param response [Net::HTTPResponse, Exception, nil] Attempt outcome.
        #
        # @return [Boolean]
        def retryable?(response)
          return false if response.nil? || FATAL_NETWORK_ERRORS.any? { |klass| response.is_a?(klass) }
          return true if response.is_a?(StandardError)

          code = response.code.to_i
          code == 429 || code >= 500
        end

        # Computes sleep duration honoring `Retry-After` up to 30 seconds.
        #
        # @param response [Net::HTTPResponse, Exception] Attempt outcome.
        # @param default_delay [Integer] Default backoff delay.
        #
        # @return [Integer]
        def retry_wait(response, default_delay)
          wait = response.respond_to?(:[]) ? response['retry-after']&.to_i : nil
          wait&.positive? ? [wait, 30].min : default_delay
        end

        # Reports whether the response content or status indicates a CAPTCHA or bot block.
        #
        # @param body [String] Response body.
        # @param html_title [String, nil] HTML title.
        # @param code [String, Integer] HTTP status code.
        #
        # @return [Boolean]
        def captcha_response?(body, html_title, code)
          body.match?(CAPTCHA_PATTERN) || html_title.to_s.match?(/captcha|robot|access denied/i) || %w[403 429].include?(code.to_s)
        end
      end
    end
  end
end
