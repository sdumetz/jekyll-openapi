require "yaml"
require "json"
require_relative "dereferencer"
require_relative "parameters"

module JekyllOpenAPI
  ##
  # Navigable object model over a parsed OpenAPI document.
  #
  # Absorbs the spec-aware traversal that would otherwise live in templates:
  # enumerating operations (including `x-` extension methods), filtering by tag,
  # merging path-level with operation-level parameters, and surfacing the
  # component collections (schemas, security schemes, servers) that a reference
  # page needs. `$ref`s stay navigable but keep their names (see Reference), so
  # templates can link named schemas instead of inlining them.
  class Document
    HTTP_METHODS = %w[get put post delete options head patch trace query].freeze
    PATH_ITEM_FIELDS = %w[summary description servers parameters $ref].freeze

    attr_reader :data

    # @param data [Hash] a parsed OpenAPI document (dereferenced or not)
    def initialize(data, logger: JekyllOpenAPI.logger)
      @data = data
      @logger = logger
    end

    # Convenience loader for YAML or JSON files
    def self.load_file(path, logger: JekyllOpenAPI.logger)
      data = if File.extname(path) == ".json"
        JSON.parse(File.read(path))
      else
        YAML.safe_load_file(path, aliases: true)
      end
      new(data, logger: logger)
    end

    # @return [Hash] a copy of the document in which every local `$ref` is a lazy
    #   Reference (navigable, name-preserving, resolved on demand); memoized
    def dereferenced
      @dereferenced ||= Dereferencer.new(@data, logger: @logger).dereference
    end

    def info
      dereferenced["info"] || {}
    end

    def tags
      dereferenced["tags"] || []
    end

    def paths
      dereferenced["paths"] || {}
    end

    # Declared servers (empty when the document omits them).
    def servers
      dereferenced["servers"] || []
    end

    # Top-level security requirements applied to every operation by default.
    def security
      dereferenced["security"] || []
    end

    # The whole `components` object. Prefer the named helpers below.
    def components
      dereferenced["components"] || {}
    end

    ##
    # Named schema map, e.g. for a "Models" reference section. Values keep their
    # nested `$ref`s as References, so a template can render each schema's body
    # and cross-link by name (see Schema#name) rather than inline everything.
    # @return [Hash{String => Object}]
    def schemas
      components["schemas"] || {}
    end

    # Named security scheme map (apiKey/http/oauth2/openIdConnect definitions).
    # @return [Hash{String => Object}]
    def security_schemes
      components["securitySchemes"] || {}
    end

    ##
    # Flat list of every operation in the document, in path order.
    # `x-`-prefixed extension methods (e.g. webDAV verbs) are included,
    # with the prefix stripped in "method" and kept in "raw_method".
    #
    # Each entry is a string-keyed Hash (Liquid-friendly):
    #   "path"               [String]  e.g. "/scenes/{scene}"
    #   "method"             [String]  e.g. "get" or "mkcol"
    #   "raw_method"         [String]  e.g. "get" or "x-mkcol"
    #   "operation"          [Hash]    the Operation object
    #   "parameters"         [Array]   path-level and operation-level parameters, merged
    #   "grouped_parameters" [Hash]    same, grouped by location (see Parameters.group)
    #
    # @param tag [String, nil] only operations tagged with this tag
    def operations(tag: nil)
      @operations ||= build_operations
      return @operations unless tag
      @operations.select { |op| Array(op["operation"]["tags"]).include?(tag) }
    end

    # @return [Hash{String => Array}] tag name => operations, following the tags declaration order
    def operations_by_tag
      tags.to_h { |t| [t["name"], operations(tag: t["name"])] }
    end

    private

    def build_operations
      paths.flat_map do |path, path_item|
        # A path item (and, less regularly, an operation) may itself be a $ref;
        # follow it so referenced operations are not silently dropped.
        path_item = follow(path_item)
        next [] unless path_item.is_a?(Hash)
        path_item.flat_map do |key, value|
          if key == "additionalOperations"
            # OpenAPI 3.2: a map of custom HTTP method name => Operation Object.
            value = follow(value)
            next [] unless value.is_a?(Hash)
            value.filter_map do |method, operation|
              build_operation(path, path_item, method.downcase, method, operation)
            end
          else
            next [] if PATH_ITEM_FIELDS.include?(key)
            next [] unless HTTP_METHODS.include?(key) || key.start_with?("x-")
            operation = follow(value)
            # `x-` is OpenAPI's extension mechanism, not a method namespace: a
            # path-item extension is only an operation when it actually carries an
            # Operation Object. `operationId`/`responses` mark one; vendor metadata
            # (x-internal, x-codegen, …) has neither and must not become a phantom
            # method. Standard HTTP verbs are always operations.
            next [] if operation.is_a?(Hash) && key.start_with?("x-") &&
              !(operation.key?("operationId") || operation.key?("responses"))

            [build_operation(path, path_item, key.delete_prefix("x-"), key, operation)].compact
          end
        end
      end
    end

    # @return [Hash, nil] a normalized operation entry, or nil when `operation`
    #   is not an Operation Object
    def build_operation(path, path_item, method, raw_method, operation)
      operation = follow(operation)
      return unless operation.is_a?(Hash)

      params = Parameters.merge(path_item["parameters"], operation["parameters"])
      {
        "path" => path,
        "method" => method,
        "raw_method" => raw_method,
        "operation" => operation,
        "parameters" => params,
        "grouped_parameters" => Parameters.group(params, logger: @logger),
      }
    end

    # Resolve a $ref used where a mapping (path item / operation) is expected.
    def follow(node)
      node.is_a?(Reference) ? node.resolve : node
    end
  end
end
