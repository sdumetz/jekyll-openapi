require "json"
require_relative "json_pointer"

module JekyllOpenAPI
  ##
  # Lazy, name-preserving stand-in for a JSON `$ref`.
  #
  # The Dereferencer replaces each `{"$ref" => ...}` node with a Reference
  # rather than inlining its target. This keeps the reference *graph* — and the
  # component *name* — intact, which buys three things the old inlining threw
  # away:
  #
  #   * renderers/templates can link to a named schema instead of always
  #     expanding it (see Schema#name);
  #   * a schema reused N times resolves to one shared object, not N deep copies;
  #   * recursion terminates, because targets are only followed on demand.
  #
  # For read access a Reference transparently delegates to its resolved target
  # (`ref["type"]`, `ref.dig("schema", "pattern")`, iteration), so plain
  # hash-walking templates keep working unchanged. `#reference?`, `#name` and
  # `#ref` expose the pointer for code that wants to link rather than follow.
  class Reference
    # Shared per-dereference state: the linked root (for pointer resolution) and
    # the logger. Populated by the Dereferencer once the whole tree is linked.
    Context = Struct.new(:root, :logger)

    attr_reader :ref, :overrides

    # @param ref [String] the raw pointer, e.g. "#/components/schemas/Pet"
    # @param context [Context] shared resolution state
    # @param overrides [Hash] sibling summary/description overriding the target
    def initialize(ref, context, overrides = {})
      @ref = ref
      @context = context
      @overrides = overrides
    end

    def reference?
      true
    end

    # True when the pointer is local to the current document (starts with "#").
    def local?
      @ref.is_a?(String) && @ref.start_with?("#")
    end

    # True when the pointer targets another file or URL (unsupported for now).
    def external?
      !local?
    end

    # Component name, e.g. "Pet" for "#/components/schemas/Pet"; nil when external.
    def name
      return nil unless local?
      @name ||= JSONPointer.unescape(@ref.delete_prefix("#").split("/").last)
    end

    # The target node, lazily resolved and memoized, with `summary`/`description`
    # overrides applied. Nested `$ref`s inside it are themselves References.
    # Returns nil (warning once) for external or unresolvable pointers.
    def resolve
      return @resolved if @resolved_computed
      @resolved_computed = true
      @resolved = compute_resolution
    end

    # --- hash-like read delegation to the resolved target --------------------

    def [](key)
      return @ref if key == "$ref"
      target = resolve
      mapping?(target) ? target[key] : nil
    end

    def key?(key)
      return true if key == "$ref"
      target = resolve
      mapping?(target) && target.key?(key)
    end
    alias_method :include?, :key?

    def fetch(key, *default)
      return self[key] if key?(key)
      return yield(key) if block_given?
      return default.first unless default.empty?
      raise KeyError, "key not found: #{key.inspect}"
    end

    def dig(key, *rest)
      value = self[key]
      return value if rest.empty? || value.nil?
      value.respond_to?(:dig) ? value.dig(*rest) : nil
    end

    def each(&block)
      target = resolve
      target.each(&block) if target.respond_to?(:each)
    end
    alias_method :each_pair, :each

    # Liquid indexes us like the hash we stand for (it calls #to_liquid on every
    # value and does not patch arbitrary objects), so hand it back ourselves.
    def to_liquid
      self
    end

    # A Reference merges like the hash it stands for (used by Parameters.merge).
    def to_hash
      target = resolve
      target.is_a?(Hash) ? target : { "$ref" => @ref }
    end
    alias_method :to_h, :to_hash

    # Serialize back to a $ref node. Finite by construction (it never expands the
    # target), so `oapi_dereference | jsonify` stays bounded even for recursive
    # schemas, and round-trips to a valid OpenAPI reference.
    def to_json(*args)
      { "$ref" => @ref }.to_json(*args)
    end

    private

    def mapping?(node)
      node.is_a?(Hash) || node.is_a?(Reference)
    end

    def compute_resolution
      unless local?
        @context.logger.warn("external or invalid $ref left unresolved: #{@ref.inspect}")
        return nil
      end
      target = JSONPointer.resolve(@context.root, @ref.delete_prefix("#"))
      if target.nil?
        @context.logger.warn("unresolvable $ref: #{@ref}")
        return nil
      end
      # Apply OpenAPI 3.1 sibling overrides without disturbing the shared target
      # (so diamond reuse keeps object identity when there are no overrides).
      return target unless target.is_a?(Hash) && !@overrides.empty?
      target.merge(@overrides)
    end
  end
end
