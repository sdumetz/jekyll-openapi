require_relative "json_pointer"

module JekyllOpenAPI
  ##
  # Recursively resolves local `$ref` pointers in an OpenAPI document.
  # External references (other files, URLs) are left in place with a warning.
  # Circular references are detected and left in place instead of recursing forever.
  class Dereferencer
    def initialize(root, logger: JekyllOpenAPI.logger)
      @root = root
      @logger = logger
    end

    def self.dereference(root, logger: JekyllOpenAPI.logger)
      new(root, logger: logger).dereference
    end

    # @return a deep copy of the document with every local $ref replaced by its target
    def dereference(node = @root, stack = [])
      case node
      when Hash
        if node.key?("$ref")
          resolve(node, stack)
        else
          node.transform_values { |value| dereference(value, stack) }
        end
      when Array
        node.map { |value| dereference(value, stack) }
      else
        node
      end
    end

    private

    def resolve(node, stack)
      ref = node["$ref"]
      unless ref.is_a?(String) && ref.start_with?("#")
        @logger.warn("external or invalid $ref left unresolved: #{ref.inspect}")
        return node
      end
      if stack.include?(ref)
        @logger.warn("circular $ref left unresolved: #{ref}")
        return node
      end

      target = JSONPointer.resolve(@root, ref.delete_prefix("#"))
      if target.nil?
        @logger.warn("unresolvable $ref: #{ref}")
        return node
      end

      resolved = dereference(target, stack + [ref])
      # OpenAPI 3.1 allows summary/description as siblings of $ref, overriding the target's
      overrides = node.slice("summary", "description")
      if resolved.is_a?(Hash) && !overrides.empty?
        resolved.merge(overrides)
      else
        resolved
      end
    end
  end
end
