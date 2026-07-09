module JekyllOpenAPI
  ##
  # Classifies a media-type string so templates pick a schema representation
  # without brittle `== "application/xml"` comparisons that miss `text/xml`,
  # `application/*+xml`, or a trailing `; charset=…` parameter.
  module ContentType
    # @return [String] one of "xml", "json", "text", "binary"
    def self.representation(content_type)
      ct = normalize(content_type)
      return "xml" if ct == "application/xml" || ct == "text/xml" || ct.end_with?("+xml")
      return "json" if ct == "application/json" || ct.end_with?("+json")
      return "text" if ct.start_with?("text/")
      "binary"
    end

    def self.xml?(content_type)
      representation(content_type) == "xml"
    end

    # Strip any `; charset=…`/parameters and normalize case/whitespace.
    def self.normalize(content_type)
      content_type.to_s.split(";").first.to_s.strip.downcase
    end
    private_class_method :normalize
  end
end
