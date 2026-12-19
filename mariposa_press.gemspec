# frozen_string_literal: true

require_relative 'lib/mariposa_press/version'

Gem::Specification.new do |spec|
  spec.name          = 'mariposa_press'
  spec.version       = MariposaPress::VERSION
  spec.authors       = ['Tj Vanderpoel']
  spec.email         = ['bougyman@hey.com']
  spec.summary       = 'Compile AsciiDoc manuscripts into single-file interactive HTML books and plain text.'
  spec.description   = 'Opinionated Ruby + AsciiDoc publishing engine for paginated two-page spreads, ' \
                       'full-bleed photographic covers, draft-gated previews, and terminal-friendly plain text.'
  spec.homepage      = 'https://github.com/rubyists/mariposa_press'
  spec.license       = 'MIT'
  spec.required_ruby_version = '>= 3.3'

  spec.metadata['allowed_push_host'] = 'https://rubygems.org'
  spec.metadata['source_code_uri'] = spec.homepage
  spec.metadata['changelog_uri'] = "#{spec.homepage}/blob/main/Changelog.md"
  spec.metadata['rubygems_mfa_required'] = 'true'

  spec.files = Dir.glob('{assets,exe,lib}/**/*') + %w[LICENSE Readme.adoc]
  spec.bindir        = 'exe'
  spec.executables   = ['mariposa_press']
  spec.require_paths = ['lib']

  spec.add_dependency 'asciidoctor', '~> 2.0'
  spec.add_dependency 'base64'
  spec.add_dependency 'logger'
end
