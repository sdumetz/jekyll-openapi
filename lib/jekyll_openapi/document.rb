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
  # and merging path-level with operation-level parameters.
  class Document
    HTTP_METHODS = %w[get put post delete options head patch trace].freeze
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

    # @return [Hash] the document with all local $refs resolved (memoized)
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
        next [] unless path_item.is_a?(Hash)
        path_item.filter_map do |key, operation|
          next if PATH_ITEM_FIELDS.include?(key)
          next unless HTTP_METHODS.include?(key) || key.start_with?("x-")
          next unless operation.is_a?(Hash)

          params = Parameters.merge(path_item["parameters"], operation["parameters"])
          {
            "path" => path,
            "method" => key.delete_prefix("x-"),
            "raw_method" => key,
            "operation" => operation,
            "parameters" => params,
            "grouped_parameters" => Parameters.group(params, logger: @logger),
          }
        end
      end
    end
  end
end
