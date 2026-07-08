require "cgi"
require_relative "../schema"

module JekyllOpenAPI
  module SchemaRenderer
    ##
    # Renders a JSON-Schema as semantic, linkable HTML.
    #
    # Unlike the TypeScript/XML renderers — which always follow `$ref`s and
    # inline everything — this renderer works in *link mode*: a reference to a
    # named component schema becomes an anchor to that schema's definition
    # (`#schema-<name>`) instead of being expanded. Anonymous inline schemas are
    # rendered structurally. That keeps operation bodies compact, cross-links
    # reused types, and makes recursion terminate for free (a link is never
    # followed).
    #
    # Markup is semantic and class-annotated (`<dl>`/`<ul>`/`<div>`, never
    # tables); all styling is left to the consumer. Every class is `oapi-`
    # prefixed. Emitted text is HTML-escaped.
    #
    # Descriptions are plain-escaped by default. Pass a `markdown:` callable
    # (`text -> html`) to render them as markdown instead — the core library has
    # no markdown engine of its own, so the caller supplies one (the Jekyll
    # filter wires in the site's converter; see Filters#oapi_html_schema).
    class HTML
      # Fragment prefix for a named schema, e.g. "schema-Pet". A Models section
      # anchors each definition with the matching id (see oapi_schema_anchor).
      ANCHOR_PREFIX = "schema-"

      def self.anchor(name)
        "#{ANCHOR_PREFIX}#{name}"
      end

      # @param markdown [#call, nil] a `text -> html` converter for descriptions;
      #   when nil, descriptions are HTML-escaped plain text
      def initialize(logger: JekyllOpenAPI.logger, markdown: nil)
        @logger = logger
        @markdown = markdown
      end

      def self.render(schema, logger: JekyllOpenAPI.logger, markdown: nil)
        new(logger: logger, markdown: markdown).render(schema)
      end

      # @param input [Hash, Reference, Schema] a JSON-Schema
      # @return [String] HTML
      def render(input)
        schema = Schema.wrap(input)

        if schema.named_reference?
          # Link, don't follow. Any use-site (sibling) description still shows.
          return annotate(link(schema), schema.override_description)
        end
        if schema.reference?
          # External/unnamed ref: surface the pointer, don't fake a type.
          return ref_code(schema)
        end
        unless schema.mapping?
          @logger.warn("not a valid schema object: #{schema.raw.inspect}")
          return ""
        end

        html = base(schema)
        return "" if html.nil?
        annotate(html, schema.description)
      end

      private

      def base(schema)
        return composition(schema) if schema.composition
        return type_union(schema) if schema.type_union?

        case schema.type
        when "object" then object(schema)
        when "array" then array(schema)
        when "string" then string(schema)
        when "null" then span("oapi-type", "null")
        when nil
          @logger.warn("not a valid schema object: #{schema.raw.inspect}")
          nil
        else
          primitive(schema)
        end
      end

      def object(schema)
        rows = schema.properties.map do |key, property|
          required = schema.required?(key)
          name = "#{span("oapi-prop-name", key)}#{required ? required_marker : ""}"
          <<~ROW.chomp
            <div class="oapi-prop#{required ? " oapi-prop-required" : ""}">
            <dt>#{name}</dt>
            <dd>#{render(property)}</dd>
            </div>
          ROW
        end
        rows << additional_row(schema)
        "<dl class=\"oapi-object\">#{rows.compact.join}</dl>"
      end

      # additionalProperties: a schema (typed map), `true` (open) or absent.
      def additional_row(schema)
        value =
          if (additional = schema.additional_properties)
            render(additional)
          elsif schema["additionalProperties"] == true
            span("oapi-type", "any")
          end
        return nil unless value
        <<~ROW.chomp
          <div class="oapi-prop oapi-prop-additional">
          <dt>#{span("oapi-additional-key", "additional properties")}</dt>
          <dd>#{value}</dd>
          </div>
        ROW
      end

      def array(schema)
        "<div class=\"oapi-array\">#{span("oapi-array-label", "array of")} #{render(schema.items)}</div>"
      end

      def string(schema)
        if schema.enum
          values = schema.enum.map { |value| "<li>#{code("oapi-enum-value", value)}</li>" }.join
          "<ul class=\"oapi-enum\">#{values}</ul>"
        else
          primitive(schema, "string")
        end
      end

      def primitive(schema, type = schema.type)
        html = span("oapi-type", type)
        html += " #{span("oapi-format", "(#{schema.format})")}" if schema.format
        html += " #{code("oapi-pattern", "/#{schema.pattern}/")}" if schema.pattern
        html
      end

      def composition(schema)
        keyword, members = schema.composition
        items = members.map { |member| "<li>#{render(member)}</li>" }.join
        "<ul class=\"oapi-union\" data-kind=\"#{keyword}\">#{items}</ul>"
      end

      # OpenAPI 3.1 type array, e.g. ["string", "null"]
      def type_union(schema)
        types = schema.declared_type
        parts = (types - ["null"]).map { |type| base(schema.with_type(type)) }
        parts << span("oapi-nullable", "null") if types.include?("null")
        parts.join(" #{span("oapi-or", "|")} ")
      end

      def link(schema)
        name = schema.name
        "<a class=\"oapi-ref\" href=\"##{ANCHOR_PREFIX}#{CGI.escapeHTML(name)}\">#{escape(name)}</a>"
      end

      def ref_code(schema)
        code("oapi-ref-external", schema.ref)
      end

      def annotate(html, description)
        return html if description.nil? || description.empty?
        # A markdown converter returns trusted HTML; without one, escape the text.
        body = @markdown ? @markdown.call(description) : escape(description)
        "#{html}<div class=\"oapi-desc\">#{body}</div>"
      end

      def required_marker
        "<span class=\"oapi-required\">required</span>"
      end

      def span(cls, text)
        "<span class=\"#{cls}\">#{escape(text)}</span>"
      end

      def code(cls, text)
        "<code class=\"#{cls}\">#{escape(text)}</code>"
      end

      def escape(text)
        CGI.escapeHTML(text.to_s)
      end
    end
  end
end
