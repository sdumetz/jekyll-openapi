require_relative "reference"

module JekyllOpenAPI
  ##
  # Helpers for OpenAPI Parameter objects.
  # @see https://spec.openapis.org/oas/v3.1.0.html#parameter-object
  module Parameters
    # "querystring" is OpenAPI 3.2: a single parameter describing the entire
    # query string through `content` (its `name` is not used in serialization).
    LOCATIONS = %w[query querystring path header cookie].freeze

    # A parameter may arrive inline (Hash) or as a $ref (Reference). Both read
    # like a mapping, so both are valid parameter objects here.
    def self.mapping?(param)
      param.is_a?(Hash) || param.is_a?(Reference)
    end

    ##
    # Groups a parameter list by location ("in").
    # Always returns all five location keys so templates can test emptiness.
    # @param params [Array<Hash>, nil]
    # @return [Hash{String => Array<Hash>}]
    def self.group(params, logger: JekyllOpenAPI.logger)
      output = LOCATIONS.to_h { |location| [location, []] }
      Array(params).each do |param|
        location = mapping?(param) ? param["in"] : nil
        if output.key?(location)
          output[location] << param
        else
          logger.warn("invalid parameter location #{location.inspect} in #{param.inspect}")
        end
      end
      unless output["querystring"].empty? || output["query"].empty?
        logger.warn("`in: querystring` must not be combined with `in: query` parameters")
      end
      output
    end

    ##
    # Merges path-item level and operation level parameter lists.
    # An operation parameter overrides a path one with the same (name, in) pair.
    # A querystring parameter overrides on location alone: its name is not used
    # in serialization and only one may describe the query string.
    # @return [Array<Hash>]
    def self.merge(path_params, operation_params)
      merged = {}
      (Array(path_params) + Array(operation_params)).each do |param|
        next unless mapping?(param)
        name = param["in"] == "querystring" ? nil : param["name"]
        merged[[name, param["in"]]] = param
      end
      merged.values
    end
  end
end
