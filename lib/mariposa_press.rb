# frozen_string_literal: true

# Top-level namespace for Rubyists gems.
module Rubyists
  # Opinionated Ruby + AsciiDoc multimedia novel publishing engine.
  module MariposaPress
  end
end

require_relative 'mariposa_press/version'
require_relative 'mariposa_press/paths'
require_relative 'mariposa_press/config'
require_relative 'mariposa_press/draft'
require_relative 'mariposa_press/typography'
require_relative 'mariposa_press/asciidoctor_runner'
require_relative 'mariposa_press/covers'
require_relative 'mariposa_press/text_converter'
require_relative 'mariposa_press/word_count'
require_relative 'mariposa_press/archive/digest_index'
require_relative 'mariposa_press/archive/post'
require_relative 'mariposa_press/archive/collection'
require_relative 'mariposa_press/archive/chapter_map'
require_relative 'mariposa_press/archive/chapter'
require_relative 'mariposa_press/archive/book'
require_relative 'mariposa_press/archive/index_notes'
require_relative 'mariposa_press/archive/index_renderer'
require_relative 'mariposa_press/archive/auditor'
require_relative 'mariposa_press/spotify/url'
require_relative 'mariposa_press/spotify/http_client'
require_relative 'mariposa_press/spotify/metadata_parser'
require_relative 'mariposa_press/spotify/cache'
require_relative 'mariposa_press/spotify/entity_fetcher'
require_relative 'mariposa_press/spotify_resolver'
require_relative 'mariposa_press/soundtrack/models'
require_relative 'mariposa_press/soundtrack/share_loader'
require_relative 'mariposa_press/soundtrack/card_extractor'
require_relative 'mariposa_press/soundtrack/renderer'
require_relative 'mariposa_press/soundtrack'
require_relative 'mariposa_press/cloudflare/client'
require_relative 'mariposa_press/cloudflare/log_table'
require_relative 'mariposa_press/cloudflare_access'
require_relative 'mariposa_press/builder/reader_stager'
require_relative 'mariposa_press/builder/manifest_writer'
require_relative 'mariposa_press/builder/text_exporter'
require_relative 'mariposa_press/builder/scaffolder'
require_relative 'mariposa_press/builder'
require_relative 'mariposa_press/cli/option_parser'
require_relative 'mariposa_press/cli/commands'
require_relative 'mariposa_press/cli'
