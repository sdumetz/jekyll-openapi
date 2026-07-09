require_relative "helper"

class TestExamples < Minitest::Test
  def normalize(object)
    JekyllOpenAPI::Examples.normalize(object)
  end

  def test_named_example_objects
    param = {
      "name" => "match",
      "examples" => {
        "simple" => { "value" => "foo", "description" => "one word" },
        "quoted" => { "value" => "\"foo bar\"", "summary" => "phrase" },
      },
    }
    result = normalize(param)
    assert_equal 2, result.size
    assert_equal({ "name" => "simple", "value" => "foo", "summary" => nil, "description" => "one word" }, result[0])
    assert_equal "quoted", result[1]["name"]
    assert_equal "phrase", result[1]["summary"]
  end

  def test_schema_level_array_examples
    param = { "schema" => { "type" => "string", "examples" => %w[a b] } }
    result = normalize(param)
    assert_equal %w[a b], result.map { |e| e["value"] }
    assert_nil result.first["name"]
  end

  def test_singular_example
    result = normalize({ "example" => 42 })
    assert_equal [{ "name" => nil, "value" => 42, "summary" => nil, "description" => nil }], result
  end

  def test_object_examples_take_priority_over_schema_examples
    param = {
      "examples" => { "one" => { "value" => "top" } },
      "schema" => { "examples" => %w[ignored] },
    }
    assert_equal ["top"], normalize(param).map { |e| e["value"] }
  end

  def test_schema_examples_are_the_fallback
    param = { "schema" => { "example" => "from-schema" } }
    assert_equal ["from-schema"], normalize(param).map { |e| e["value"] }
  end

  def test_empty_and_non_mapping_inputs
    assert_empty normalize({})
    assert_empty normalize({ "examples" => {} })
    assert_empty normalize(nil)
    assert_empty normalize("not a hash")
  end

  def test_works_through_a_reference
    doc = JekyllOpenAPI::Dereferencer.new({
      "components" => { "examples" => { "Foo" => { "value" => "shared" } } },
      "param" => { "examples" => { "foo" => { "$ref" => "#/components/examples/Foo" } } },
    }).dereference
    result = normalize(doc["param"])
    assert_equal "shared", result.first["value"]
    assert_equal "foo", result.first["name"]
  end
end
