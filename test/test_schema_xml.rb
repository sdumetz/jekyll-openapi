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
end
