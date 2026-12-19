# frozen_string_literal: true

require 'base64'
require 'json'
require 'minitest/autorun'
require 'stringio'
require 'tmpdir'
require_relative '../lib/mariposa_press'

module TestSupport
  TINY_PNG = Base64.decode64(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  ).freeze

  def run_cli(*args)
    out = StringIO.new
    err = StringIO.new
    code = Rubyists::MariposaPress::CLI.run(args, io: out, err:)
    [code, out.string, err.string]
  end
end
