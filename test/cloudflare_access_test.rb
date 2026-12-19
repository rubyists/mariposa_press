# frozen_string_literal: true

require_relative 'helper'

class CloudflareAccessTest < Minitest::Test
  Access = Rubyists::MariposaPress::CloudflareAccess

  def test_bearer_token_and_tfstate_account_discovery
    Dir.mktmpdir do |dir|
      tfstate = write_tfstate(Pathname(dir) / 'terraform.tfstate')
      access = Access.new(env: { 'CLOUDFLARE_API_TOKEN' => 'tok-xyz' }, tfstate:)

      assert_equal({ 'Authorization' => 'Bearer tok-xyz' }, access.auth_headers)
      assert_equal 'acct-123', access.account_id_from_state
    end
  end

  def test_legacy_api_key_auth_headers
    access = Access.new(env: { 'CLOUDFLARE_API_KEY' => 'key-1', 'CLOUDFLARE_EMAIL' => 'reader@example.com' })

    assert_equal({ 'X-Auth-Email' => 'reader@example.com', 'X-Auth-Key' => 'key-1' }, access.auth_headers)
  end

  def test_log_table_formatting
    access = Access.new(env: { 'CLOUDFLARE_API_TOKEN' => 'tok' })
    table = access.format_log_table([sample_row('a@example.com', allowed: true), sample_row('b@example.com', allowed: false)])

    assert_includes table, 'ALLOW'
    assert_includes table, 'DENY'
    assert_includes table, 'a@example.com'
  end

  private

  def sample_row(email, allowed:)
    { 'created_at' => '2026-01-01T00:00:00Z', 'allowed' => allowed, 'user_email' => email,
      'app_domain' => 'book.example.com', 'action' => 'login' }
  end

  def write_tfstate(path)
    attrs = { 'account_id' => 'acct-123' }
    state = { 'resources' => [{ 'type' => 'cloudflare_pages_project', 'instances' => [{ 'attributes' => attrs }] }] }
    path.tap { |file| file.write(JSON.generate(state)) }
  end
end
