require_relative "reference"

module JekyllOpenAPI
  ##
  # Normalized, ref-aware view over a JSON-Schema node, shared by every schema
  # renderer.
  #
  # It centralises the two things that used to be copy-pasted (and drift) across
  # the TypeScript and XML renderers: the type *inference* that fills in an
  # omitted `type`, and the `$ref` *following* with cycle detection. A new
  # renderer (JSON example, HTML, …) implements formatting only — it never walks
  # raw hashes or re-infers types.
  #
  # Schemas are immutable and carry the set of `$ref` pointers already followed
  # on the current path (`seen`), so following a self-referential schema stops
  # instead of looping, while genuine reuse (the same schema in two branches)
  # is never mistaken for a cycle.
  class Schema
    # Sentinel returned by #follow when a `$ref` points back onto the path.
    CYCLE = :cycle

    def self.wrap(node, seen = [])
      node.is_a?(Schema) ? node : new(node, seen)
    end

    attr_reader :seen

    def initialize(node, seen = [])
      @node = node
      @seen = seen
    end

    def raw
      @node
    end

    # Whether this wraps something readable as a schema object.
    def mapping?
      @node.is_a?(Hash) || @node.is_a?(Reference)
    end

    def reference?
      @node.is_a?(Reference)
    end

    # Component name of the referenced schema, or nil when not a (local) ref.
    def name
      reference? ? @node.name : nil
    end

    def ref
      reference? ? @node.ref : nil
    end

    # A local $ref to a named component — the kind an HTML renderer links to
    # rather than inlines. External refs (no local name) return false.
    def named_reference?
      reference? && !name.nil?
    end

    # The use-site description sitting beside a $ref (a 3.1 sibling override),
    # if any. Lets a renderer annotate a link without expanding its target.
    def override_description
      reference? ? @node.overrides["description"] : nil
    end

    # Follow a `$ref` one hop.
    # @return [Schema] the target when resolvable,
    #   CYCLE when the ref is already on the current path,
    #   nil when external or unresolvable (a warning is emitted by Reference).
    def follow
      return self unless reference?
      return CYCLE if @seen.include?(@node.ref)
      target = @node.resolve
      target.nil? ? nil : Schema.new(target, @seen + [@node.ref])
    end

    # Raw read, delegating through a Reference transparently.
    def [](key)
      mapping? ? @node[key] : nil
    end

    def dig(*keys)
      mapping? ? @node.dig(*keys) : nil
    end

    # --- composition ---------------------------------------------------------

    # @return [Array(String, Array<Schema>), nil] e.g. ["oneOf", [Schema, ...]]
    def composition
      %w[oneOf anyOf allOf].each do |keyword|
        members = self[keyword]
        return [keyword, members.map { |m| child(m) }] if members.is_a?(Array)
      end
      nil
    end

    # --- type ----------------------------------------------------------------

    def declared_type
      self["type"]
    end

    def type_union?
      declared_type.is_a?(Array)
    end

    # Single inferred type, mirroring what most tooling assumes when `type` is
    # omitted. Returns nil for a type union (see #type_union?) or the unknown.
    def type
      declared = declared_type
      return declared if declared.is_a?(String)
      return nil if declared.is_a?(Array)
      return "object" if self["properties"] || self["additionalProperties"]
      return "array" if self["items"]
      return "string" if self["enum"]
      nil
    end

    # A copy of this schema with `type` pinned to one member of a type union.
    def with_type(single)
      node = @node.is_a?(Hash) ? @node.merge("type" => single) : @node
      Schema.new(node, @seen)
    end

    # --- object --------------------------------------------------------------

    def properties
      (self["properties"] || {}).map { |key, node| [key, child(node)] }
    end

    def required?(key)
      Array(self["required"]).include?(key)
    end

    # @return [Schema, nil] the additionalProperties schema, only when it is a
    #   schema object (the boolean `true`/`false` forms carry no shape to render)
    def additional_properties
      value = self["additionalProperties"]
      value.is_a?(Hash) || value.is_a?(Reference) ? child(value) : nil
    end

    # --- array ---------------------------------------------------------------

    def items
      child(self["items"])
    end

    # --- leaf metadata -------------------------------------------------------

    def enum = self["enum"]
    def format = self["format"]
    def pattern = self["pattern"]
    def summary = self["summary"]
    def description = self["description"]
    def example = self["example"]
    def examples = self["examples"]
    def xml = self["xml"] || {}

    private

    # Descending into a member keeps the current cycle path (no ref followed).
    def child(node)
      Schema.wrap(node, @seen)
    end
  end
end
