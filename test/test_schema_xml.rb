require_relative "helper"

class TestXMLRenderer < Minitest::Test
  def setup
    @logger = CollectingLogger.new
    @renderer = JekyllOpenAPI::SchemaRenderer::XML.new(logger: @logger)
  end

  def test_simple_string
    assert_equal "<xml>string</xml>", @renderer.render({ "type" => "string" })
  end

  def test_string_with_example
    assert_equal "<name>doggie</name>",
      @renderer.render({ "type" => "string", "example" => "doggie" }, "", "name")
  end

  def test_object_with_children
    schema = {
      "type" => "object",
      "xml" => { "name" => "pet" },
      "properties" => {
        "name" => { "type" => "string" },
        "age" => { "type" => "integer" },
      },
    }
    expected = <<~XML.chomp
      <pet>
        <name>string</name>
        <age>integer</age>
      </pet>
    XML
    assert_equal expected, @renderer.render(schema)
  end

  def test_xml_attribute_property
    schema = {
      "type" => "object",
      "xml" => { "name" => "pet" },
      "properties" => {
        "id" => { "type" => "integer", "xml" => { "attribute" => true } },
        "name" => { "type" => "string" },
      },
    }
    result = @renderer.render(schema)
    assert_includes result, '<pet id="integer">'
    refute_includes result, "<id>"
  end

  def test_namespace_and_prefix
    schema = {
      "type" => "string",
      "xml" => { "name" => "n", "prefix" => "ns", "namespace" => "http://example.com" },
    }
    assert_equal '<ns:n xmlns:ns="http://example.com">string</ns:n>', @renderer.render(schema)
  end

  def test_unwrapped_array
    schema = { "type" => "array", "items" => { "type" => "string" } }
    result = @renderer.render(schema, "", "tags")
    assert_includes result, "<tags>string</tags>"
    assert_includes result, "<!-- Array of <tags> -->"
  end

  def test_wrapped_array
    schema = {
      "type" => "array",
      "xml" => { "name" => "pets", "wrapped" => true },
      "items" => { "type" => "string" },
    }
    result = @renderer.render(schema)
    assert_includes result, "<pets>"
    assert_includes result, "<pet>string</pet>"
    assert_includes result, "</pets>"
  end

  def test_invalid_schema_warns_and_returns_empty
    assert_equal "", @renderer.render(nil)
    refute_empty @logger.messages
  end

  def test_nullable_type_union_renders_first_non_null_member
    schema = { "type" => %w[string null] }
    assert_equal "<n>string</n>", @renderer.render(schema, "", "n")
    assert_empty @logger.messages
  end

  def test_false_example_is_not_treated_as_absent
    # example is only surfaced for string content; a falsy value must still count
    # as present rather than falling through to the "string" placeholder.
    schema = { "type" => "string", "example" => false }
    assert_equal "<flag>false</flag>", @renderer.render(schema, "", "flag")
  end

  def test_schema_examples_array_is_used_for_content
    # OpenAPI 3.1 spells a schema's examples as an array of values.
    schema = { "type" => "string", "examples" => %w[doggie kitty] }
    assert_equal "<pet>doggie</pet>", @renderer.render(schema, "", "pet")
  end

  def test_example_object_map_on_a_schema_is_not_interpreted
    # A schema's `examples` must be an array in 3.1; the media-type Example Object
    # map is not valid here, so it is not mined for a sample value.
    schema = { "type" => "string", "examples" => { "a" => { "value" => "doggie" } } }
    assert_equal "<pet>string</pet>", @renderer.render(schema, "", "pet")
  end

  def test_additional_properties_map_is_valid_not_a_warning
    schema = { "additionalProperties" => { "type" => "string" } }
    assert_equal "<map></map>", @renderer.render(schema, "", "map")
    assert_empty @logger.messages
  end
end
