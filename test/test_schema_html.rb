require_relative "helper"

class TestHTMLRenderer < Minitest::Test
  def setup
    @logger = CollectingLogger.new
    @renderer = JekyllOpenAPI::SchemaRenderer::HTML.new(logger: @logger)
  end

  # Wrap inline docs so their $refs become References, the way Document does.
  def link(doc)
    JekyllOpenAPI::Dereferencer.new(doc, logger: @logger).dereference
  end

  def test_named_reference_becomes_a_link
    doc = link({
      "components" => { "schemas" => { "Pet" => { "type" => "object" } } },
      "root" => { "field" => { "$ref" => "#/components/schemas/Pet" } },
    })
    html = @renderer.render(doc.dig("root", "field"))
    assert_equal '<a class="oapi-ref" href="#schema-Pet">Pet</a>', html
    assert_empty @logger.messages
  end

  def test_raw_undereferenced_ref_still_links
    # A plain {"$ref" => ...} hash that never went through the Dereferencer:
    # link mode only needs the pointer, so it must render the same link.
    html = @renderer.render({ "$ref" => "#/components/schemas/Pet" })
    assert_equal '<a class="oapi-ref" href="#schema-Pet">Pet</a>', html
    assert_empty @logger.messages
  end

  def test_raw_ref_use_site_description_annotates_the_link
    html = @renderer.render({ "$ref" => "#/components/schemas/User", "description" => "the owner" })
    assert_includes html, 'href="#schema-User"'
    assert_includes html, '<div class="oapi-desc">the owner</div>'
  end

  def test_external_reference_is_shown_as_code_not_a_link
    doc = link({ "root" => { "field" => { "$ref" => "other.yml#/Pet" } } })
    html = @renderer.render(doc.dig("root", "field"))
    assert_includes html, "oapi-ref-external"
    assert_includes html, "other.yml#/Pet"
    refute_includes html, "<a "
  end

  def test_object_renders_semantic_list_with_required_marker
    schema = {
      "type" => "object",
      "required" => ["name"],
      "properties" => { "name" => { "type" => "string" }, "age" => { "type" => "integer" } },
    }
    html = @renderer.render(schema)
    assert_includes html, '<dl class="oapi-object">'
    assert_includes html, '<span class="oapi-prop-name">name</span><span class="oapi-required">required</span>'
    # age is optional -> no required marker on its row
    assert_match %r{oapi-prop-name">age</span></dt>}, html
    refute_includes html, "<table"
  end

  def test_array_of_reference_links_the_item
    doc = link({
      "components" => { "schemas" => { "Pet" => { "type" => "object" } } },
      "root" => { "type" => "array", "items" => { "$ref" => "#/components/schemas/Pet" } },
    })
    html = @renderer.render(doc["root"])
    assert_includes html, '<div class="oapi-array">'
    assert_includes html, "array of"
    assert_includes html, 'href="#schema-Pet">Pet</a>'
  end

  def test_enum_renders_as_list
    html = @renderer.render({ "type" => "string", "enum" => %w[on off] })
    assert_equal '<ul class="oapi-enum"><li><code class="oapi-enum-value">on</code></li>' \
      '<li><code class="oapi-enum-value">off</code></li></ul>', html
  end

  def test_oneof_renders_union_list
    doc = link({
      "components" => { "schemas" => { "Pet" => { "type" => "object" } } },
      "root" => { "oneOf" => [{ "type" => "string" }, { "$ref" => "#/components/schemas/Pet" }] },
    })
    html = @renderer.render(doc["root"])
    assert_includes html, '<ul class="oapi-union" data-kind="oneOf">'
    assert_includes html, 'href="#schema-Pet"'
  end

  def test_primitive_shows_format_and_pattern
    html = @renderer.render({ "type" => "string", "format" => "date-time", "pattern" => "^x$" })
    assert_includes html, '<span class="oapi-type">string</span>'
    assert_includes html, '<span class="oapi-format">(date-time)</span>'
    assert_includes html, '<code class="oapi-pattern">/^x$/</code>'
  end

  def test_nullable_type_union
    html = @renderer.render({ "type" => %w[string null] })
    assert_includes html, '<span class="oapi-type">string</span>'
    assert_includes html, '<span class="oapi-nullable">null</span>'
  end

  def test_additional_properties_map_and_open
    typed = @renderer.render({ "type" => "object", "additionalProperties" => { "type" => "integer" } })
    assert_includes typed, "oapi-prop-additional"
    assert_includes typed, '<span class="oapi-type">integer</span>'

    open = @renderer.render({ "type" => "object", "additionalProperties" => true })
    assert_includes open, '<span class="oapi-type">any</span>'
  end

  def test_html_is_escaped
    schema = {
      "type" => "object",
      "properties" => { "a" => { "type" => "string", "description" => "use <b> & co" } },
      "enum" => nil,
    }
    html = @renderer.render(schema)
    assert_includes html, "use &lt;b&gt; &amp; co"
    refute_includes html, "<b>"
  end

  def test_reference_use_site_description_annotates_the_link
    doc = link({
      "components" => { "schemas" => { "User" => { "type" => "object" } } },
      "root" => { "owner" => { "$ref" => "#/components/schemas/User", "description" => "the primary owner" } },
    })
    html = @renderer.render(doc.dig("root", "owner"))
    assert_includes html, 'href="#schema-User"'
    assert_includes html, '<div class="oapi-desc">the primary owner</div>'
  end

  def test_recursive_schema_links_instead_of_looping
    doc = link({ "components" => { "schemas" => {
      "Node" => { "type" => "object", "properties" => {
        "children" => { "type" => "array", "items" => { "$ref" => "#/components/schemas/Node" } },
      } },
    } } })
    html = @renderer.render(doc.dig("components", "schemas", "Node"))
    assert_includes html, 'href="#schema-Node">Node</a>'
    assert_empty @logger.messages
  end

  def test_description_uses_injected_markdown_converter
    renderer = JekyllOpenAPI::SchemaRenderer::HTML.new(
      logger: @logger, markdown: ->(text) { "<p>#{text}</p>" }
    )
    html = renderer.render({ "type" => "string", "description" => "see *docs*" })
    # markdown output is trusted HTML and is not re-escaped
    assert_includes html, '<div class="oapi-desc"><p>see *docs*</p></div>'
  end

  def test_description_is_escaped_without_a_converter
    html = @renderer.render({ "type" => "string", "description" => "a <b> & c" })
    assert_includes html, '<div class="oapi-desc">a &lt;b&gt; &amp; c</div>'
  end

  def test_anchor_helper
    assert_equal "schema-Pet", JekyllOpenAPI::SchemaRenderer::HTML.anchor("Pet")
  end
end

# The filter picks up whatever `markdownify` is mounted beside it (Jekyll
# provides one). Exercised here without Liquid by including the module directly.
class TestHTMLSchemaFilterMarkdown < Minitest::Test
  class WithMarkdown
    include JekyllOpenAPI::Filters
    def markdownify(text) = "<p>MD:#{text}</p>"
  end

  class WithoutMarkdown
    include JekyllOpenAPI::Filters
  end

  def test_filter_renders_markdown_when_a_converter_is_present
    out = WithMarkdown.new.oapi_html_schema({ "type" => "string", "description" => "hello *world*" })
    assert_includes out, '<div class="oapi-desc"><p>MD:hello *world*</p></div>'
  end

  def test_filter_falls_back_to_escaped_text_without_a_converter
    out = WithoutMarkdown.new.oapi_html_schema({ "type" => "string", "description" => "a <b>" })
    assert_includes out, '<div class="oapi-desc">a &lt;b&gt;</div>'
  end
end
