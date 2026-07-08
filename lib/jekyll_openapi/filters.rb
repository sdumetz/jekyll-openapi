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
    # Replace every local $ref with a lazy, name-preserving Reference. Reads
    # walk through transparently; recursion and reuse are handled (see Reference).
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

    # Named schema map of a full document (for a "Models" reference section)
    def oapi_schemas(input)
      document(input).schemas
    end

    # Named security scheme map of a full document
    def oapi_security_schemes(input)
      document(input).security_schemes
    end

    # Declared servers of a full document
    def oapi_servers(input)
      document(input).servers
    end

    # Render a JSON-Schema as a TypeScript-like string
    def oapi_schema(input)
      SchemaRenderer::TypeScript.render(input)
    end

    # Render a JSON-Schema as a simplified XML example
    def oapi_xml_schema(input)
      SchemaRenderer::XML.render(input)
    end

    # Render a JSON-Schema as semantic HTML, linking named component schemas to
    # their #schema-<name> anchor instead of inlining them. Descriptions are
    # rendered as markdown when a converter is available (inside Jekyll), else as
    # escaped plain text.
    def oapi_html_schema(input)
      SchemaRenderer::HTML.render(input, markdown: markdown_formatter)
    end

    # Anchor id for a named schema, e.g. "Pet" => "schema-Pet". Use it for the
    # matching `id` on a Models section so the renderer's links resolve.
    def oapi_schema_anchor(name)
      SchemaRenderer::HTML.anchor(name)
    end

    private

    # A `text -> html` markdown converter, or nil when none is reachable. Reuses
    # whatever `markdownify` filter is mounted alongside us (Jekyll registers
    # one, and it resolves the site's configured converter via the Liquid
    # context); outside Jekyll there is none, so descriptions stay plain text.
    def markdown_formatter
      return nil unless respond_to?(:markdownify)
      ->(text) { markdownify(text) }
    end

    # Memoize per input so several filter calls on the same document
    # (tags, then operations per tag) only dereference it once. Keyed by object
    # identity: the hash holds the input as key, so it can't be GC'd and have its
    # object_id recycled onto a different document (which a bare object_id key
    # would alias to a stale, wrong Document).
    def document(input)
      @oapi_documents ||= {}.compare_by_identity
      @oapi_documents[input] ||= Document.new(input)
    end
  end
end
