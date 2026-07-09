require_relative "jekyll_openapi/version"
require_relative "jekyll_openapi/json_pointer"
require_relative "jekyll_openapi/reference"
require_relative "jekyll_openapi/dereferencer"
require_relative "jekyll_openapi/parameters"
require_relative "jekyll_openapi/examples"
require_relative "jekyll_openapi/anchors"
require_relative "jekyll_openapi/content_type"
require_relative "jekyll_openapi/headers"
require_relative "jekyll_openapi/schema"
require_relative "jekyll_openapi/document"
require_relative "jekyll_openapi/schema_renderer/typescript"
require_relative "jekyll_openapi/schema_renderer/xml"
require_relative "jekyll_openapi/schema_renderer/html"
require_relative "jekyll_openapi/filters"

module JekyllOpenAPI
  # Default logger writes to stderr. Replace with any object responding to
  # #warn(message), e.g. an adapter around Jekyll.logger.
  class << self
    attr_writer :logger

    def logger
      @logger ||= StderrLogger.new
    end
  end

  class StderrLogger
    def warn(message)
      Kernel.warn("JekyllOpenAPI: #{message}")
    end
  end
end
