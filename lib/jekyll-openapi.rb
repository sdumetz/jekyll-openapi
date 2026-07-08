##
# Gem entry point, matching the gem name so Jekyll's plugin manager can
# `require "jekyll-openapi"` directly from a `plugins:` config entry.
require_relative "jekyll_openapi"

# When loaded inside Jekyll, install the filters and logger automatically.
# Outside Jekyll this is a no-op: register filters yourself with
# Liquid::Template.register_filter(JekyllOpenAPI::Filters).
require_relative "jekyll_openapi/jekyll_plugin" if defined?(::Jekyll)
