# frozen_string_literal: true

require 'json'
require 'net/http'
require 'uri'

module Rubyists
  module MariposaPress
    # Cloudflare Zero Trust Access HTTP client and output formatters.
    module Cloudflare
      # Pure-Ruby `Net::HTTP` client for Cloudflare Zero Trust Access endpoints.
      class Client
        # Cloudflare REST API v4 base URL.
        API_BASE = 'https://api.cloudflare.com/client/v4'

        # Initializes a Cloudflare API client with credential and account discovery settings.
        #
        # @param env [Hash] Environment mapping (`ENV` by default).
        # @param tfstate [Pathname, String, nil] Optional OpenTofu/Terraform state path.
        # @param zone_name [String, nil] Optional zone hostname used to discover `account_id`.
        # @param default_email [String, nil] Fallback email for legacy API key authentication.
        def initialize(env: ENV, tfstate: nil, zone_name: nil, default_email: nil)
          @env = env
          @tfstate = tfstate ? Pathname(tfstate) : nil
          @zone_name = zone_name
          @default_email = default_email
        end

        # Issues an authenticated GET request against the Cloudflare API.
        #
        # @param path [String] API path starting with `/`.
        #
        # @return [Hash] Parsed JSON response payload.
        def get(path) = request(:get, path)

        # Issues an authenticated POST request with a JSON body against the Cloudflare API.
        #
        # @param path [String] API path starting with `/`.
        # @param body [Hash] Request payload hash.
        #
        # @return [Hash] Parsed JSON response payload.
        def post(path, body:) = request(:post, path, body:)

        # Resolves authentication headers from API key + email or bearer token.
        #
        # @return [Hash{String => String}]
        def auth_headers
          return api_key_headers unless @env['CLOUDFLARE_API_KEY'].to_s.empty?
          return { 'Authorization' => "Bearer #{@env['CLOUDFLARE_API_TOKEN']}" } unless @env['CLOUDFLARE_API_TOKEN'].to_s.empty?

          raise 'Set CLOUDFLARE_API_KEY (and CLOUDFLARE_EMAIL) or CLOUDFLARE_API_TOKEN.'
        end

        # Discovers `account_id` from `ENV`, local `terraform.tfstate`, or a zone lookup.
        #
        # @return [String]
        def resolve_account_id
          acct = @env['CLOUDFLARE_ACCOUNT_ID'].to_s
          return acct unless acct.empty?

          acct = account_id_from_state || account_id_from_zone
          return acct unless acct.to_s.empty?

          raise 'Could not determine CLOUDFLARE_ACCOUNT_ID ' \
                '(set CLOUDFLARE_ACCOUNT_ID or cloudflare.tfstate / cloudflare.zone_name in mariposa.yml).'
        end

        # Extracts `account_id` from a local OpenTofu/Terraform state JSON file when present.
        #
        # @return [String, nil]
        def account_id_from_state
          return nil unless @tfstate&.file?

          resources = Array(JSON.parse(@tfstate.read(encoding: 'UTF-8'))['resources'])
          match = find_account_resource(resources)
          match&.dig('instances', 0, 'attributes', 'account_id')
        rescue JSON::ParserError
          nil
        end

        private

        # Finds the preferred Terraform resource containing an `account_id` attribute.
        #
        # @param resources [Array<Hash>] State resources list.
        #
        # @return [Hash, nil]
        def find_account_resource(resources)
          resources.find { |res| res['type'] == 'cloudflare_pages_project' } ||
            resources.find { |res| res.dig('instances', 0, 'attributes', 'account_id') }
        end

        # Builds legacy `X-Auth-Email` / `X-Auth-Key` headers.
        #
        # @return [Hash{String => String}]
        def api_key_headers
          email = @env['CLOUDFLARE_EMAIL'].to_s
          email = @default_email.to_s if email.empty?
          raise 'Set CLOUDFLARE_EMAIL when using CLOUDFLARE_API_KEY.' if email.empty?

          { 'X-Auth-Email' => email, 'X-Auth-Key' => @env['CLOUDFLARE_API_KEY'].to_s }
        end

        # Resolves `account_id` via the Cloudflare `/zones` endpoint when `@zone_name` is set.
        #
        # @return [String, nil]
        def account_id_from_zone
          return nil if @zone_name.to_s.empty?

          get("/zones?name=#{URI.encode_www_form_component(@zone_name)}").dig('result', 0, 'account', 'id')
        end

        # Performs an HTTPS JSON request and checks `success` for GET calls.
        #
        # @param method [Symbol] `:get` or `:post`.
        # @param path [String] API path.
        # @param body [Hash, nil] Optional JSON payload.
        #
        # @return [Hash]
        def request(method, path, body: nil)
          uri = URI.parse("#{API_BASE}#{path}")
          req = build_http_request(method, uri, body:)
          res = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 20) { |http| http.request(req) }
          parse_response(res, method)
        end

        # Constructs an authenticated `Net::HTTP` request object.
        #
        # @param method [Symbol] `:get` or `:post`.
        # @param uri [URI] Target URI.
        # @param body [Hash, nil] Optional JSON body.
        #
        # @return [Net::HTTPRequest]
        def build_http_request(method, uri, body:)
          klass = { get: Net::HTTP::Get, post: Net::HTTP::Post }.fetch(method)
          req = klass.new(uri)
          auth_headers.each { |key, val| req[key] = val }
          attach_json_body(req, body) if body
          req
        end

        # Attaches a JSON request body and content-type header.
        #
        # @param req [Net::HTTPRequest] Outbound request.
        # @param body [Hash] Request payload.
        #
        # @return [void]
        def attach_json_body(req, body)
          req['Content-Type'] = 'application/json'
          req.body = JSON.generate(body)
        end

        # Parses JSON response text and raises on Cloudflare GET errors.
        #
        # @param res [Net::HTTPResponse] HTTP response.
        # @param method [Symbol] HTTP verb used.
        #
        # @return [Hash]
        def parse_response(res, method)
          parsed = JSON.parse(res.body)
          return parsed if parsed['success'] == true || method == :post

          raise "Cloudflare API error: #{JSON.generate(parsed['errors'] || parsed)}"
        end
      end
    end
  end
end
