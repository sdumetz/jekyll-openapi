require_relative "../schema"

module JekyllOpenAPI
  module SchemaRenderer
    ##
    # Renders a JSON-Schema as a simplified TypeScript-like textual representation.
    # Traversal, type inference and `$ref` following live in {Schema}; this class
    # only decides how each shape prints.
    # @see https://datatracker.ietf.org/doc/html/draft-bhutton-json-schema-00
    class TypeScript
      def initialize(logger: JekyllOpenAPI.logger)
        @logger = logger
      end

      def self.render(schema, logger: JekyllOpenAPI.logger)
        new(logger: logger).render(schema)
      end

      # @param input [Hash, Reference, Schema] a JSON-Schema
      # @param prefix [String] current indentation
      # @return [String]
      def render(input, prefix = "")
        schema = Schema.wrap(input)

        if schema.reference?
          followed = schema.follow
          # A cycle prints the schema's name (e.g. "Node") instead of looping.
          return schema.name.to_s if followed == Schema::CYCLE
          return "" if followed.nil?
          return render(followed, prefix)
        end

        unless schema.mapping?
          @logger.warn("not a valid schema object: #{schema.raw.inspect}")
          return ""
        end

        str = base(schema, prefix)
        return "" if str.nil?
        annotate(str, schema)
      end

      private

      def base(schema, prefix)
        if (composition = schema.composition)
          keyword, members = composition
          separator = keyword == "allOf" ? " & " : " | "
          return members.map { |member| render(member, prefix) }.join(separator)
        end
        return type_union(schema, prefix) if schema.type_union?

        case schema.type
        when "object" then object(schema, prefix)
        when "array" then "[ #{render(schema.items, prefix)} ]"
        when "string" then string(schema)
        when "null" then "null"
        when nil
          @logger.warn("not a valid schema object: #{schema.raw.inspect}")
          nil
        else
          primitive(schema)
        end
      end

      # OpenAPI 3.1 / JSON-Schema type arrays, e.g. type: [string, "null"]
      def type_union(schema, prefix)
        types = schema.declared_type
        rendered = (types - ["null"]).map { |t| base(schema.with_type(t), prefix) }
        rendered.push("null") if types.include?("null")
        rendered.join(" | ")
      end

      def object(schema, prefix)
        str = "{"
        schema.properties.each do |key, property|
          optional = schema.required?(key) ? "" : "?"
          str += "\n#{prefix}  #{key}#{optional}: #{render(property, prefix + "  ")}"
        end
        if (additional = schema.additional_properties)
          str += "\n#{prefix}  [#{additional.type}]?: #{render(additional, prefix + "  ")}"
        elsif schema["additionalProperties"] == true
          # open map with an unconstrained value type; `false` is the closed
          # default and needs no annotation
          str += "\n#{prefix}  [string]?: any"
        end
        "#{str}\n#{prefix}}"
      end

      def string(schema)
        if schema.enum
          schema.enum.map { |value| "\"#{value}\"" }.join("|")
        elsif schema.format == "binary"
          "Buffer"
        else
          "\"string\""
        end
      end

      def primitive(schema)
        str = schema.type.to_s
        str += " (#{schema.format})" if schema.format
        str
      end

      def annotate(str, schema)
        str = "#{str} // /#{schema.pattern}/" if schema.pattern
        if schema.summary
          str = "#{str} //#{schema.summary}"
        elsif schema.description
          padding = "".rjust(str.length, " ")
          str = "#{str} //#{schema.description.split("\n").join("\n#{padding} //")}"
        end
        str
      end
    end
  end
end
