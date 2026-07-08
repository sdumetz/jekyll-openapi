module JekyllOpenAPI
  module SchemaRenderer
    ##
    # Renders a JSON-Schema as a simplified XML representation of the object,
    # honoring the OpenAPI `xml` metadata object (name, prefix, namespace,
    # attribute, wrapped).
    # @see https://spec.openapis.org/oas/v3.1.0.html#xml-object
    class XML
      def initialize(logger: JekyllOpenAPI.logger)
        @logger = logger
      end

      def self.render(schema, logger: JekyllOpenAPI.logger)
        new(logger: logger).render(schema)
      end

      # @param input [Hash] a JSON-Schema
      # @param prefix [String] current indentation
      # @param name [String] element name when the schema has no xml.name
      # @return [String]
      def render(input, prefix = "", name = "xml")
        unless input.is_a?(Hash) && (input["type"] || input["properties"] || input["items"])
          @logger.warn("not a valid schema object: #{input.inspect}")
          return ""
        end

        xml_def = input["xml"] || {}
        name = xml_def["name"] || name
        name = "#{xml_def["prefix"]}:#{name}" if xml_def["prefix"]
        attrs = {}
        if xml_def["namespace"]
          ns_attr = xml_def["prefix"] ? "xmlns:#{xml_def["prefix"]}" : "xmlns"
          attrs[ns_attr] = xml_def["namespace"]
        end

        type = input["type"]
        type ||= "object" if input["properties"]
        type ||= "array" if input["items"]

        case type
        when "array"
          array(input, prefix, name, attrs, wrapped: xml_def["wrapped"])
        when "object"
          content = ""
          (input["properties"] || {}).each do |key, schema|
            if schema.is_a?(Hash) && schema.dig("xml", "attribute")
              attrs[schema.dig("xml", "name") || key] = attribute_value(schema)
            else
              content += "\n#{render(schema, prefix + "  ", key)}"
            end
          end
          element(name, attrs, content, prefix)
        when "string"
          element(name, attrs, string_content(input), prefix)
        else
          content = type.to_s
          content += comment(" (#{input["format"]})") if input["format"]
          content += comment(input["summary"]) if input["summary"]
          element(name, attrs, content, prefix)
        end
      end

      private

      def array(input, prefix, name, attrs, wrapped: false)
        unless wrapped
          return "#{render(input["items"], prefix, name)}\n#{prefix}#{comment("Array of <#{name}>")}"
        end
        item = render(input["items"], prefix + "  ", singular(name))
        content = "\n#{item}\n#{prefix + "  "}#{comment("Array of <#{singular(name)}>")}"
        element(name, attrs, content, prefix)
      end

      def element(name, attrs, content, prefix)
        str_attrs = attrs.map { |key, value| " #{key}=\"#{value}\"" }.join
        closing = content.include?("\n") ? "\n#{prefix}" : ""
        "#{prefix}<#{name}#{str_attrs}>#{content}#{closing}</#{name}>"
      end

      def string_content(input)
        content = if input["format"] == "binary"
          "Buffer"
        elsif input["example"]
          input["example"].to_s
        elsif input["examples"].is_a?(Hash) && !input["examples"].empty?
          input["examples"].values.first["value"].to_s
        else
          "string"
        end
        if input["summary"]
          content += "  #{comment(input["summary"])}"
        elsif input["pattern"]
          content += comment("/#{input["pattern"]}/")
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
