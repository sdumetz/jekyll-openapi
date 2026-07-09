require_relative "reference"

module JekyllOpenAPI
  ##
  # Flattens the several places and shapes OpenAPI examples take into one list,
  # so a template never has to care where an example came from.
  #
  # Sources, in priority order, for a Parameter or Media Type object:
  #   1. +examples+        — a map of named Example Objects ({summary, description, value})
  #   2. +example+         — a single, unnamed value
  #   3. +schema.examples+ — JSON-Schema examples: an array of values (3.1), or
  #                          (tolerated) a named map like (1)
  #   4. +schema.example+  — a single, unnamed value
  #
  # The first non-empty source wins — this mirrors the spec's "example XOR
  # examples" rule while still reaching the schema-level fallback, so callers get
  # the same result whether examples live on the parameter (3.x style) or on its
  # schema. Each entry is a plain, string-keyed Hash so it is Liquid-friendly:
  # {"name", "value", "summary", "description"} (name is nil for unnamed values).
  module Examples
    # @param object [Hash, Reference] a Parameter or Media Type object
    # @return [Array<Hash>] normalized examples ([] when there are none)
    def self.normalize(object)
      return [] unless mapping?(object)

      from_map_or_array(object["examples"]) ||
        from_value(object["example"]) ||
        from_map_or_array(dig(object, "schema", "examples")) ||
        from_value(dig(object, "schema", "example")) ||
        []
    end

    def self.mapping?(node)
      node.is_a?(Hash) || node.is_a?(Reference)
    end
    private_class_method :mapping?

    def self.dig(object, *keys)
      object.respond_to?(:dig) ? object.dig(*keys) : nil
    end
    private_class_method :dig

    # A map of named Example Objects, or a JSON-Schema array of raw values.
    def self.from_map_or_array(examples)
      case examples
      when Hash
        return nil if examples.empty?
        examples.map do |name, example|
          entry(name, value_of(example), example["summary"], example["description"])
        end
      when Array
        return nil if examples.empty?
        examples.map { |value| entry(nil, value, nil, nil) }
      end
    end
    private_class_method :from_map_or_array

    def self.from_value(example)
      return nil if example.nil?
      [entry(nil, example, nil, nil)]
    end
    private_class_method :from_value

    # An Example Object wraps its payload under "value"; a bare scalar is itself.
    def self.value_of(example)
      mapping?(example) ? example["value"] : example
    end
    private_class_method :value_of

    def self.entry(name, value, summary, description)
      { "name" => name, "value" => value, "summary" => summary, "description" => description }
    end
    private_class_method :entry
  end
end
