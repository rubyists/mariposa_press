# frozen_string_literal: true

require 'json'
require 'minitest/autorun'
require 'pathname'
require 'tmpdir'
require 'mariposa_press'

class CloudflareAccessTest < Minitest::Test
  def test_auth_headers_and_tfstate_discovery_and_table_formatting
    Dir.mktmpdir do |dir|
      tfstate = Pathname(dir) / 'terraform.tfstate'
      tfstate.write(JSON.generate({
        'resources' => [
          {
            'type' => 'cloudflare_pages_project',
            'instances' => [{ 'attributes' => { 'account_id' => 'acct-123' } }]
          }
        ]
      }))

      access = MariposaPress::CloudflareAccess.new(
        env: { 'CLOUDFLARE_API_TOKEN' => 'tok-xyz' },
        tfstate: tfstate
      )
      assert_equal({ 'Authorization' => 'Bearer tok-xyz' }, access.auth_headers)
      assert_equal 'acct-123', access.account_id_from_state

      key_access = MariposaPress::CloudflareAccess.new(
        env: { 'CLOUDFLARE_API_KEY' => 'key-1', 'CLOUDFLARE_EMAIL' => 'reader@example.com' }
      )
      assert_equal({ 'X-Auth-Email' => 'reader@example.com', 'X-Auth-Key' => 'key-1' }, key_access.auth_headers)

      table = access.format_log_table([
        { 'created_at' => '2026-01-01T00:00:00Z', 'allowed' => true, 'user_email' => 'a@example.com', 'app_domain' => 'book.example.com', 'action' => 'login' },
        { 'created_at' => '2026-01-01T00:01:00Z', 'allowed' => false, 'user_email' => 'b@example.com', 'app_domain' => 'book.example.com', 'action' => 'login' }
      ])
      assert_includes table, 'ALLOW'
      assert_includes table, 'DENY'
      assert_includes table, 'a@example.com'
    end
  end
end
