require_relative "reference"

module JekyllOpenAPI
  ##
  # Normalizes a Response object's `headers` map into a flat, ordered list —
  # the Header-object counterpart to Parameters.group. `$ref`'d headers read
  # transparently through their Reference, so the caller never special-cases them.
  # @see https://spec.openapis.org/oas/v3.1.0.html#header-object
  module Headers
    # @param response [Hash, Reference] a Response object
    # @return [Array<Hash>] {name, description, required, deprecated, schema}
    def self.list(response)
      map = (response.is_a?(Hash) || response.is_a?(Reference)) ? response["headers"] : nil
      return [] unless map.is_a?(Hash)

      map.map do |name, header|
        {
          "name" => name,
          "description" => header["description"],
          "required" => header["required"] || false,
          "deprecated" => header["deprecated"] || false,
          "schema" => header["schema"],
        }
      end
    end
  end
end
