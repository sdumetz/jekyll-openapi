require_relative "helper"

class TestTypeScriptRenderer < Minitest::Test
  def setup
    @logger = CollectingLogger.new
    @renderer = JekyllOpenAPI::SchemaRenderer::TypeScript.new(logger: @logger)
  end

  def test_object_with_required_and_optional
    schema = {
      "type" => "object",
      "required" => ["name"],
      "properties" => {
        "name" => { "type" => "string" },
        "age" => { "type" => "integer" },
      },
    }
    expected = <<~TS.chomp
      {
        name: "string"
        age?: integer
      }
    TS
    assert_equal expected, @renderer.render(schema)
  end

  def test_nested_object_indentation
    schema = {
      "type" => "object",
      "properties" => {
        "inner" => {
          "type" => "object",
          "properties" => { "leaf" => { "type" => "boolean" } },
        },
      },
    }
    expected = <<~TS.chomp
      {
        inner?: {
          leaf?: boolean
        }
      }
    TS
    assert_equal expected, @renderer.render(schema)
  end

  def test_array
    assert_equal '[ "string" ]', @renderer.render({ "type" => "array", "items" => { "type" => "string" } })
  end

  def test_enum
    schema = { "type" => "string", "enum" => %w[a b] }
    assert_equal '"a"|"b"', @renderer.render(schema)
  end

  def test_binary_string_renders_buffer
    assert_equal "Buffer", @renderer.render({ "type" => "string", "format" => "binary" })
  end

  def test_primitive_with_format
    assert_equal "integer (int64)", @renderer.render({ "type" => "integer", "format" => "int64" })
  end

  def test_pattern_annotation
    assert_equal '"string" // /^[a-z]+$/', @renderer.render({ "type" => "string", "pattern" => "^[a-z]+$" })
  end

  def test_additional_properties
    schema = { "type" => "object", "additionalProperties" => { "type" => "integer" } }
    expected = <<~TS.chomp
      {
        [integer]?: integer
      }
    TS
    assert_equal expected, @renderer.render(schema)
  end

  def test_nullable_type_array
    assert_equal '"string" | null', @renderer.render({ "type" => %w[string null] })
  end

  def test_additional_properties_true_renders_open_map
    schema = { "type" => "object", "additionalProperties" => true }
    assert_equal "{\n  [string]?: any\n}", @renderer.render(schema)
  end

  def test_additional_properties_false_is_a_closed_object
    schema = { "type" => "object", "additionalProperties" => false }
    assert_equal "{\n}", @renderer.render(schema)
  end

  def test_one_of
    schema = { "oneOf" => [{ "type" => "string" }, { "type" => "integer" }] }
    assert_equal '"string" | integer', @renderer.render(schema)
  end

  def test_all_of
    schema = { "allOf" => [{ "type" => "integer" }, { "type" => "number" }] }
    assert_equal "integer & number", @renderer.render(schema)
  end

  def test_object_type_inferred_from_properties
    schema = { "properties" => { "a" => { "type" => "integer" } } }
    assert_includes @renderer.render(schema), "a?: integer"
  end

  def test_invalid_schema_warns_and_returns_empty
    assert_equal "", @renderer.render("not a schema")
    refute_empty @logger.messages
  end

  def test_description_annotation_aligns_continuation
    schema = { "type" => "integer", "description" => "line one\nline two" }
    result = @renderer.render(schema)
    lines = result.split("\n")
    assert_equal "integer //line one", lines[0]
    assert_equal "        //line two", lines[1]
  end

  def test_reference_is_followed_and_inlined
    doc = {
      "components" => { "schemas" => { "Status" => { "type" => "string", "enum" => %w[on off] } } },
      "root" => { "field" => { "$ref" => "#/components/schemas/Status" } },
    }
    linked = JekyllOpenAPI::Dereferencer.new(doc, logger: @logger).dereference
    assert_equal '"on"|"off"', @renderer.render(linked.dig("root", "field"))
    assert_empty @logger.messages
  end

  def test_recursive_schema_terminates_and_names_the_cycle
    doc = { "components" => { "schemas" => {
      "Node" => { "type" => "object", "properties" => {
        "children" => { "type" => "array", "items" => { "$ref" => "#/components/schemas/Node" } },
      } },
    } } }
    linked = JekyllOpenAPI::Dereferencer.new(doc, logger: @logger).dereference
    result = @renderer.render(linked.dig("components", "schemas", "Node"))
    # It expands one level, then prints the schema name where it would recurse.
    assert_includes result, "children?: [ Node ]"
    # ...and, unlike the old inliner, does not warn about the cut-off ref node.
    assert_empty @logger.messages
  end
end
