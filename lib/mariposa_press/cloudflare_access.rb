# frozen_string_literal: true

require 'json'
require_relative 'cloudflare/client'
require_relative 'cloudflare/log_table'

module Rubyists
  module MariposaPress
    # Inspects Cloudflare Zero Trust Access logs and revokes active user sessions.
    class CloudflareAccess
      # Builds a {CloudflareAccess} instance from project paths and `mariposa.yml`.
      #
      # @param paths [Paths] Book paths.
      # @param config [Config] Book configuration.
      # @param env [Hash] Environment hash.
      # @param io [IO] Standard output stream.
      # @param err [IO] Standard error stream.
      #
      # @return [CloudflareAccess]
      def self.for_project(paths:, config:, env: ENV, io: $stdout, err: $stderr)
        cf_cfg = config.cloudflare
        tfstate = resolve_tfstate(paths, config, cf_cfg)
        new(env:, tfstate:, zone_name: cf_cfg['zone_name'], default_email: cf_cfg['email'], io:, err:)
      end

      # Resolves the OpenTofu/Terraform state path from config or standard repo locations.
      #
      # @param paths [Paths] Book paths.
      # @param config [Config] Book configuration.
      # @param cf_cfg [Hash] Cloudflare configuration hash.
      #
      # @return [Pathname, nil]
      def self.resolve_tfstate(paths, config, cf_cfg)
        return config.resolve_path(cf_cfg['tfstate']) if cf_cfg['tfstate']

        [paths.root / 'infra/cloudflare/terraform.tfstate', paths.root.parent / 'infra/cloudflare/terraform.tfstate'].find(&:file?)
      end

      private_class_method :resolve_tfstate

      # Initializes a Cloudflare Access facade composing {Cloudflare::Client}.
      #
      # @param env [Hash] Environment mapping.
      # @param tfstate [Pathname, String, nil] Optional state file path.
      # @param zone_name [String, nil] Optional zone hostname.
      # @param default_email [String, nil] Optional fallback API email.
      # @param client [Cloudflare::Client, nil] Optional injected HTTP client.
      # @param io [IO] Standard output stream.
      # @param err [IO] Standard error stream.
      def initialize(env: ENV, tfstate: nil, zone_name: nil, default_email: nil, client: nil, io: $stdout, err: $stderr) # rubocop:disable Metrics/ParameterLists
        @client = client || Cloudflare::Client.new(env:, tfstate:, zone_name:, default_email:)
        @io = io
        @err = err
      end

      # Prints recent Zero Trust Access login attempts as a table or pretty JSON.
      #
      # @param limit [Integer] Maximum number of log entries to fetch.
      # @param json [Boolean] Whether to emit raw pretty-printed JSON.
      #
      # @return [Array<Hash>] Fetched access log rows.
      def logs(limit: 15, json: false)
        acct = @client.resolve_account_id
        results = @client.get("/accounts/#{acct}/access/logs/access_requests?limit=#{Integer(limit)}&direction=desc")['result'] || []
        render_logs(results, json:)
        results
      end

      # Revokes active Cloudflare Access sessions for each supplied email address.
      #
      # @param emails [Array<String>] Reader email addresses to revoke.
      #
      # @return [Array<String>] Email addresses whose revocation failed (empty on full success).
      def logout(emails)
        raise 'At least one email address is required for access logout.' if emails.nil? || emails.empty?

        acct = @client.resolve_account_id
        emails.reject { |email| revoke_email?(acct, email) }
      end

      # @return [Hash{String => String}] Resolved authentication headers.
      def auth_headers = @client.auth_headers

      # @return [String, nil] Account ID read from local Terraform/OpenTofu state.
      def account_id_from_state = @client.account_id_from_state

      # @param rows [Array<Hash>] Raw Cloudflare Access log entries.
      # @return [String] Aligned log table.
      def format_log_table(rows) = Cloudflare::LogTable.format(rows)

      private

      # Writes fetched access log rows to `@io`.
      #
      # @param results [Array<Hash>] Log rows.
      # @param json [Boolean] Whether to emit raw JSON.
      #
      # @return [void]
      def render_logs(results, json:)
        return @io.puts(JSON.pretty_generate(results)) if json
        return @io.puts('No access requests logged.') if results.empty?

        @io.puts Cloudflare::LogTable.format(results)
      end

      # Sends a single session revocation request and logs the outcome.
      #
      # @param acct [String] Cloudflare account ID.
      # @param email [String] Email address to revoke.
      #
      # @return [Boolean]
      def revoke_email?(acct, email)
        data = @client.post("/accounts/#{acct}/access/organizations/revoke_user", body: { email: })
        if data['success'] == true
          @io.puts "revoked #{email}"
          return true
        end

        @err.puts JSON.pretty_generate(data['errors'] || data)
        false
      end
    end
  end
end
