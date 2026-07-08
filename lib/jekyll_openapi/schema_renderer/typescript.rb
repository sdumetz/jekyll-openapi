module JekyllOpenAPI
  module SchemaRenderer
    ##
    # Renders a JSON-Schema as a simplified TypeScript-like textual representation.
    # @see https://datatracker.ietf.org/doc/html/draft-bhutton-json-schema-00
    class TypeScript
      def initialize(logger: JekyllOpenAPI.logger)
        @logger = logger
      end

      def self.render(schema, logger: JekyllOpenAPI.logger)
        new(logger: logger).render(schema)
      end

      # @param input [Hash] a JSON-Schema
      # @param prefix [String] current indentation
      # @return [String]
      def render(input, prefix = "")
        unless input.is_a?(Hash)
          @logger.warn("not a valid schema object: #{input.inspect}")
          return ""
        end
        str = base(input, prefix)
        return "" if str.nil?
        annotate(str, input)
      end

      private

      def base(input, prefix)
        return union(input["oneOf"], prefix, " | ") if input["oneOf"]
        return union(input["anyOf"], prefix, " | ") if input["anyOf"]
        return union(input["allOf"], prefix, " & ") if input["allOf"]

        type = input["type"]
        return type_union(input, prefix) if type.is_a?(Array)
        # infer the type when omitted, as most tooling does
        type ||= "object" if input["properties"] || input["additionalProperties"]
        type ||= "array" if input["items"]
        type ||= "string" if input["enum"]

        case type
        when "object" then object(input, prefix)
        when "array" then "[ #{render(input["items"], prefix)} ]"
        when "string" then string(input)
        when "null" then "null"
        when nil
          @logger.warn("not a valid schema object: #{input.inspect}")
          nil
        else
          primitive(input, type)
        end
      end

      def union(schemas, prefix, separator)
        schemas.map { |schema| render(schema, prefix) }.join(separator)
      end

      # OpenAPI 3.1 / JSON-Schema type arrays, e.g. type: [string, "null"]
      def type_union(input, prefix)
        types = input["type"]
        rendered = (types - ["null"]).map { |t| base(input.merge("type" => t), prefix) }
        rendered.push("null") if types.include?("null")
        rendered.join(" | ")
      end

      def object(input, prefix)
        str = "{"
        (input["properties"] || {}).each do |key, schema|
          required = Array(input["required"]).include?(key)
          str += "\n#{prefix}  #{key}#{required ? "" : "?"}: #{render(schema, prefix + "  ")}"
        end
        props = input["additionalProperties"]
        if props.is_a?(Hash)
          str += "\n#{prefix}  [#{props["type"]}]?: #{render(props, prefix + "  ")}"
        end
        "#{str}\n#{prefix}}"
      end

      def string(input)
        if input["enum"]
          input["enum"].map { |v| "\"#{v}\"" }.join("|")
        elsif input["format"] == "binary"
          "Buffer"
        else
          "\"string\""
        end
      end

      def primitive(input, type)
        str = type.to_s
        str += " (#{input["format"]})" if input["format"]
        str
      end

      def annotate(str, input)
        str = "#{str} // /#{input["pattern"]}/" if input["pattern"]
        if input["summary"]
          str = "#{str} //#{input["summary"]}"
        elsif input["description"]
          padding = "".rjust(str.length, " ")
          str = "#{str} //#{input["description"].split("\n").join("\n#{padding} //")}"
        end
        str
      end
    end
  end
end
