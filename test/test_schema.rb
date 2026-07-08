require_relative "helper"

# Unit coverage for the shared traversal object that both renderers sit on.
class TestSchema < Minitest::Test
  def wrap(node)
    JekyllOpenAPI::Schema.wrap(node)
  end

  def test_infers_object_from_properties
    assert_equal "object", wrap({ "properties" => {} }).type
    assert_equal "object", wrap({ "additionalProperties" => { "type" => "string" } }).type
  end

  def test_infers_array_and_string
    assert_equal "array", wrap({ "items" => {} }).type
    assert_equal "string", wrap({ "enum" => %w[a b] }).type
  end

  def test_type_union_detected
    schema = wrap({ "type" => %w[string null] })
    assert schema.type_union?
    assert_nil schema.type
  end

  def test_composition
    keyword, members = wrap({ "oneOf" => [{ "type" => "string" }] }).composition
    assert_equal "oneOf", keyword
    assert_equal ["string"], members.map(&:type)
  end

  def test_properties_and_required
    schema = wrap({ "properties" => { "a" => { "type" => "string" } }, "required" => ["a"] })
    key, child = schema.properties.first
    assert_equal "a", key
    assert_equal "string", child.type
    assert schema.required?("a")
    refute schema.required?("missing")
  end

  def test_additional_properties_only_for_schema_forms
    assert_nil wrap({ "additionalProperties" => true }).additional_properties
    assert_nil wrap({ "additionalProperties" => false }).additional_properties
    assert_equal "string", wrap({ "additionalProperties" => { "type" => "string" } }).additional_properties.type
  end

  def test_follow_resolves_reference_and_preserves_name
    doc = {
      "components" => { "schemas" => { "Pet" => { "type" => "object" } } },
      "root" => { "pet" => { "$ref" => "#/components/schemas/Pet" } },
    }
    linked = JekyllOpenAPI::Dereferencer.new(doc).dereference
    pet = JekyllOpenAPI::Schema.wrap(linked.dig("root", "pet"))
    assert pet.reference?
    assert_equal "Pet", pet.name
    assert_equal "object", pet.follow.type
  end

  def test_follow_reports_cycle
    doc = {
      "components" => { "schemas" => {
        "Node" => { "type" => "object", "properties" => { "next" => { "$ref" => "#/components/schemas/Node" } } },
      } },
      "root" => { "start" => { "$ref" => "#/components/schemas/Node" } },
    }
    linked = JekyllOpenAPI::Dereferencer.new(doc).dereference
    # Follow into Node once, then its "next" ref points back onto the path.
    first = JekyllOpenAPI::Schema.wrap(linked.dig("root", "start")).follow
    _key, nxt = first.properties.find { |k, _| k == "next" }
    assert_equal JekyllOpenAPI::Schema::CYCLE, nxt.follow
  end
end
