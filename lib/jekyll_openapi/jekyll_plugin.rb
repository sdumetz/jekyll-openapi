require_relative "../jekyll_openapi"

module JekyllOpenAPI
  ##
  # Jekyll integration: registers the Liquid filters and routes warnings to
  # Jekyll's logger. Loaded automatically when the gem is required inside a
  # Jekyll site (see lib/jekyll-openapi.rb); kept separate so the core
  # library stays usable and testable without Jekyll.
  module JekyllPlugin
    class LoggerAdapter
      def warn(message)
        ::Jekyll.logger.warn("OpenAPI:", message)
      end
    end

    def self.register
      JekyllOpenAPI.logger = LoggerAdapter.new
      # Liquid 5.x moved filter registration onto the Environment; the
      # Template method still works but warns. Fall back to it on Liquid 4.x,
      # which has no Environment.
      if defined?(::Liquid::Environment)
        ::Liquid::Environment.default.register_filter(JekyllOpenAPI::Filters)
      else
        ::Liquid::Template.register_filter(JekyllOpenAPI::Filters)
      end
    end
  end
end

JekyllOpenAPI::JekyllPlugin.register
