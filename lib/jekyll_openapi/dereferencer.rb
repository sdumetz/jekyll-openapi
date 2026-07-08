require_relative "json_pointer"
require_relative "reference"

module JekyllOpenAPI
  ##
  # Walks an OpenAPI document once and replaces every local `$ref` node with a
  # lazy {Reference} instead of inlining its target. The reference graph and
  # component names are preserved; targets are resolved on demand (see
  # Reference), which keeps recursion finite and reused schemas shared.
  #
  # External references (other files, URLs) and unresolvable pointers surface a
  # warning when they are first followed, not while linking.
  class Dereferencer
    def initialize(root, logger: JekyllOpenAPI.logger)
      @root = root
      @logger = logger
    end

    def self.dereference(root, logger: JekyllOpenAPI.logger)
      new(root, logger: logger).dereference
    end

    # @return a deep copy of the document with every `$ref` replaced by a
    #   Reference that resolves lazily against the copy.
    def dereference
      context = Reference::Context.new(nil, @logger)
      context.root = link(@root, context)
      context.root
    end

    private

    def link(node, context)
      case node
      when Hash
        if node.key?("$ref")
          # summary/description may sit beside $ref and override the target (3.1)
          Reference.new(node["$ref"], context, node.slice("summary", "description"))
        else
          node.transform_values { |value| link(value, context) }
        end
      when Array
        node.map { |value| link(value, context) }
      else
        node
      end
    end
  end
end
