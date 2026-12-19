# frozen_string_literal: true

require 'json'
require 'net/http'
require 'pathname'
require 'uri'

module MariposaPress
  # Pure-Ruby Cloudflare Zero Trust Access operations (logs and session revocation).
  class CloudflareAccess
    API_BASE = 'https://api.cloudflare.com/client/v4'

    def self.for_project(paths:, config:, env: ENV, io: $stdout, err: $stderr)
      cf = config.cloudflare
      tfstate = if cf['tfstate']
                  config.resolve_path(cf['tfstate'])
                else
                  [paths.root / 'infra/cloudflare/terraform.tfstate',
                   paths.root.parent / 'infra/cloudflare/terraform.tfstate'].find(&:file?)
                end
      new(
        env: env,
        tfstate: tfstate,
        zone_name: cf['zone_name'],
        default_email: cf['email'],
        io: io,
        err: err
      )
    end

    def initialize(env: ENV, tfstate: nil, zone_name: nil, default_email: nil, io: $stdout, err: $stderr)
      @env = env
      @tfstate = tfstate ? Pathname(tfstate) : nil
      @zone_name = zone_name
      @default_email = default_email
      @io = io
      @err = err
    end

    def logs(limit: 15, json: false)
      acct = resolve_account_id
      data = api_request(:get, "/accounts/#{acct}/access/logs/access_requests?limit=#{Integer(limit)}&direction=desc")
      results = data['result'] || []

      if json
        @io.puts JSON.pretty_generate(results)
      elsif results.empty?
        @io.puts 'No access requests logged.'
      else
        @io.puts format_log_table(results)
      end
      true
    end

    def logout(emails)
      raise 'At least one email address is required for access logout.' if emails.nil? || emails.empty?

      acct = resolve_account_id
      ok = true
      emails.each do |email|
        data = api_request(:post, "/accounts/#{acct}/access/organizations/revoke_user", body: { email: email })
        if data['success'] == true
          @io.puts "revoked #{email}"
        else
          @err.puts JSON.pretty_generate(data['errors'] || data)
          ok = false
        end
      end
      ok
    end

    def auth_headers
      key = @env['CLOUDFLARE_API_KEY'].to_s
      token = @env['CLOUDFLARE_API_TOKEN'].to_s
      if !key.empty?
        email = @env['CLOUDFLARE_EMAIL'].to_s
        email = @default_email.to_s if email.empty?
        raise 'Set CLOUDFLARE_EMAIL when using CLOUDFLARE_API_KEY.' if email.empty?

        { 'X-Auth-Email' => email, 'X-Auth-Key' => key }
      elsif !token.empty?
        { 'Authorization' => "Bearer #{token}" }
      else
        raise 'Set CLOUDFLARE_API_KEY (and CLOUDFLARE_EMAIL) or CLOUDFLARE_API_TOKEN.'
      end
    end

    def account_id_from_state
      return nil unless @tfstate&.file?

      state = JSON.parse(@tfstate.read(encoding: 'UTF-8'))
      resources = Array(state['resources'])
      match = resources.find { |r| r['type'] == 'cloudflare_pages_project' } ||
              resources.find { |r| r.dig('instances', 0, 'attributes', 'account_id') }
      match&.dig('instances', 0, 'attributes', 'account_id')
    rescue JSON::ParserError
      nil
    end

    def format_log_table(rows)
      cells = rows.map do |r|
        [
          r['created_at'].to_s,
          r['allowed'] ? 'ALLOW' : 'DENY',
          (r['user_email'] || '-').to_s,
          (r['app_domain'] || '-').to_s,
          (r['action'] || '-').to_s
        ]
      end
      widths = (0...5).map { |col| cells.map { |row| row[col].length }.max || 0 }
      cells.map do |row|
        row.each_with_index.map { |val, idx| idx == 4 ? val : val.ljust(widths[idx]) }.join('  ')
      end.join("\n")
    end

    private

    def resolve_account_id
      env_id = @env['CLOUDFLARE_ACCOUNT_ID'].to_s
      return env_id unless env_id.empty?

      from_state = account_id_from_state
      return from_state if from_state && !from_state.empty?

      if @zone_name && !@zone_name.empty?
        data = api_request(:get, "/zones?name=#{URI.encode_www_form_component(@zone_name)}")
        zone_acct = data.dig('result', 0, 'account', 'id')
        return zone_acct if zone_acct && !zone_acct.empty?
      end

      raise 'Could not determine CLOUDFLARE_ACCOUNT_ID (set CLOUDFLARE_ACCOUNT_ID or cloudflare.tfstate / cloudflare.zone_name in mariposa.yml).'
    end

    def api_request(method, path, body: nil)
      uri = URI.parse("#{API_BASE}#{path}")
      headers = auth_headers
      req = case method
            when :get  then Net::HTTP::Get.new(uri)
            when :post then Net::HTTP::Post.new(uri)
            else raise ArgumentError, "Unsupported HTTP method: #{method}"
            end
      headers.each { |k, v| req[k] = v }
      if body
        req['Content-Type'] = 'application/json'
        req.body = JSON.generate(body)
      end

      res = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 10, read_timeout: 20) do |http|
        http.request(req)
      end
      parsed = JSON.parse(res.body)
      return parsed if parsed['success'] == true || method == :post

      raise "Cloudflare API error: #{JSON.generate(parsed['errors'] || parsed)}"
    end
  end
end
