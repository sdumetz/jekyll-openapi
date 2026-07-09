require_relative "reference"

module JekyllOpenAPI
  ##
  # Stable, deterministic fragment ids for operations and tags — the counterpart
  # to SchemaRenderer::HTML.anchor for the parts of a reference page the schema
  # renderer does not own.
  #
  # `operationId` is *optional* in OpenAPI, so a template that anchors on it
  # alone emits `id=""` (and collisions) the day an operation omits it; here the
  # method+path is the fallback. The slug matches Jekyll's default `slugify`
  # (downcase, non-alphanumeric runs to single hyphens, trimmed) so these are
  # drop-in replacements for a hand-rolled `| slugify` and keep existing anchor
  # URLs stable.
  module Anchors
    # @param op [Hash, String] an operation entry (from Document#operations) or
    #   a bare operationId
    def self.operation(op)
      id =
        if op.is_a?(Hash) || op.is_a?(Reference)
          dig(op, "operation", "operationId") || dig(op, "operationId") ||
            "#{op["method"]} #{op["path"]}"
        else
          op
        end
      slug(id)
    end

    # @param tag [Hash, String] a tag object (from Document#tags) or a bare name
    def self.tag(tag)
      name = (tag.is_a?(Hash) || tag.is_a?(Reference)) ? tag["name"] : tag
      slug(name)
    end

    # Jekyll-`slugify`-compatible (default mode) slug.
    def self.slug(text)
      text.to_s.downcase.gsub(/[^a-z0-9]+/, "-").gsub(/\A-+|-+\z/, "")
    end

    def self.dig(object, *keys)
      object.respond_to?(:dig) ? object.dig(*keys) : nil
    end
    private_class_method :dig
  end
end
