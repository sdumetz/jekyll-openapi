module JekyllOpenAPI
  ##
  # Liquid filters over the JekyllOpenAPI model and renderers.
  #
  # This module has no dependency on the liquid gem itself: it is a plain
  # module of filter methods. Consumers opt in with:
  #
  #   Liquid::Template.register_filter(JekyllOpenAPI::Filters)
  #
  # or register only a subset by wrapping the methods they want.
  module Filters
    # Resolve every local $ref in an OpenAPI document (circular-safe)
    def oapi_dereference(input)
      Dereferencer.new(input).dereference
    end

    # Group a parameter list by location: {"query" => [...], "path" => [...], ...}
    def oapi_parameters(input)
      Parameters.group(input)
    end

    # Merge path-level and operation-level parameter lists (operation wins)
    def oapi_merge_parameters(path_params, operation_params)
      Parameters.merge(path_params, operation_params)
    end

    # Flat operation list from a full document, optionally filtered by tag.
    # See Document#operations for the shape of each entry.
    def oapi_operations(input, tag = nil)
      document(input).operations(tag: tag)
    end

    # Tag list of a full document
    def oapi_tags(input)
      document(input).tags
    end

    # Render a JSON-Schema as a TypeScript-like string
    def oapi_schema(input)
      SchemaRenderer::TypeScript.render(input)
    end

    # Render a JSON-Schema as a simplified XML example
    def oapi_xml_schema(input)
      SchemaRenderer::XML.render(input)
    end

    private

    # Memoize per input so several filter calls on the same document
    # (tags, then operations per tag) only dereference it once.
    def document(input)
      @oapi_documents ||= {}
      @oapi_documents[input.object_id] ||= Document.new(input)
    end
  end
end
