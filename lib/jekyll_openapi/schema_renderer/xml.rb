require_relative "../schema"

module JekyllOpenAPI
  module SchemaRenderer
    ##
    # Renders a JSON-Schema as a simplified XML representation of the object,
    # honoring the OpenAPI `xml` metadata object (name, prefix, namespace,
    # attribute, wrapped). Traversal and `$ref` following live in {Schema}.
    # @see https://spec.openapis.org/oas/v3.1.0.html#xml-object
    class XML
      def initialize(logger: JekyllOpenAPI.logger)
        @logger = logger
      end

      def self.render(schema, logger: JekyllOpenAPI.logger)
        new(logger: logger).render(schema)
      end

      # @param input [Hash, Reference, Schema] a JSON-Schema
      # @param prefix [String] current indentation
      # @param name [String] element name when the schema has no xml.name
      # @return [String]
      def render(input, prefix = "", name = "xml")
        schema = Schema.wrap(input)

        if schema.reference?
          followed = schema.follow
          # A cyclic or unresolvable ref has no finite XML expansion here.
          return "" if followed.nil? || followed == Schema::CYCLE
          return render(followed, prefix, name)
        end

        unless schema.mapping? &&
            (schema.declared_type || schema["properties"] || schema["items"] || schema["additionalProperties"])
          @logger.warn("not a valid schema object: #{schema.raw.inspect}")
          return ""
        end

        xml_def = schema.xml
        name = xml_def["name"] || name
        name = "#{xml_def["prefix"]}:#{name}" if xml_def["prefix"]
        attrs = {}
        if xml_def["namespace"]
          ns_attr = xml_def["prefix"] ? "xmlns:#{xml_def["prefix"]}" : "xmlns"
          attrs[ns_attr] = xml_def["namespace"]
        end

        type = schema.declared_type
        # A 3.1 type union (e.g. ["string","null"]) prints as one sample element:
        # take the first non-null member rather than stringifying the array.
        type = (type - ["null"]).first if type.is_a?(Array)
        type ||= "object" if schema["properties"] || schema["additionalProperties"]
        type ||= "array" if schema["items"]

        case type
        when "array"
          array(schema, prefix, name, attrs, wrapped: xml_def["wrapped"])
        when "object"
          content = ""
          schema.properties.each do |key, property|
            if property.dig("xml", "attribute")
              attrs[property.dig("xml", "name") || key] = attribute_value(property)
            else
              content += "\n#{render(property, prefix + "  ", key)}"
            end
          end
          element(name, attrs, content, prefix)
        when "string"
          element(name, attrs, string_content(schema), prefix)
        else
          content = type.to_s
          content += comment(" (#{schema.format})") if schema.format
          content += comment(schema.summary) if schema.summary
          element(name, attrs, content, prefix)
        end
      end

      private

      def array(schema, prefix, name, attrs, wrapped: false)
        items = schema.items
        unless wrapped
          return "#{render(items, prefix, name)}\n#{prefix}#{comment("Array of <#{name}>")}"
        end
        item = render(items, prefix + "  ", singular(name))
        content = "\n#{item}\n#{prefix + "  "}#{comment("Array of <#{singular(name)}>")}"
        element(name, attrs, content, prefix)
      end

      def element(name, attrs, content, prefix)
        str_attrs = attrs.map { |key, value| " #{key}=\"#{value}\"" }.join
        closing = content.include?("\n") ? "\n#{prefix}" : ""
        "#{prefix}<#{name}#{str_attrs}>#{content}#{closing}</#{name}>"
      end

      def string_content(schema)
        content = if schema.format == "binary"
          "Buffer"
        elsif !schema.example.nil?
          schema.example.to_s
        elsif schema.examples.is_a?(Array) && !schema.examples.empty?
          # OpenAPI 3.1 / JSON-Schema: a schema's `examples` is an array of values.
          # The Example Object *map* is a media-type/parameter construct, not valid
          # on a schema, so it is deliberately not interpreted here.
          schema.examples.first.to_s
        else
          "string"
        end
        if schema.summary
          content += "  #{comment(schema.summary)}"
        elsif schema.pattern
          content += comment("/#{schema.pattern}/")
        end
        content
      end

      def attribute_value(schema)
        (schema["example"] || schema["type"] || "string").to_s
      end

      def singular(name)
        name.end_with?("s") && name.length > 1 ? name[0..-2] : "item"
      end

      def comment(str)
        "<!-- #{str} -->"
      end
    end
  end
end
