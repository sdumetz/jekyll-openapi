module JekyllOpenAPI
  ##
  # RFC 6901 JSON Pointer resolution.
  module JSONPointer
    ##
    # Resolves a JSON Pointer against a document.
    # @param doc [Hash, Array] root document
    # @param pointer [String] e.g. "/components/schemas/Scene"
    # @return [Object, nil] the referenced value, or nil if not found
    def self.resolve(doc, pointer)
      return doc if pointer.nil? || pointer.empty?
      return nil unless pointer.start_with?("/")

      pointer.split("/", -1).drop(1).reduce(doc) do |node, token|
        token = unescape(token)
        case node
        when Hash
          node.fetch(token) { return nil }
        when Array
          return nil unless /\A\d+\z/.match?(token)
          node.fetch(Integer(token)) { return nil }
        else
          return nil
        end
      end
    end

    # "~1" then "~0", in that order (RFC 6901 §4)
    def self.unescape(token)
      token.gsub("~1", "/").gsub("~0", "~")
    end
  end
end
