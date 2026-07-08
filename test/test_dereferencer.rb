require_relative "helper"

class TestDereferencer < Minitest::Test
  def setup
    @logger = CollectingLogger.new
  end

  def dereference(doc)
    JekyllOpenAPI::Dereferencer.new(doc, logger: @logger).dereference
  end

  def test_ref_becomes_a_lazy_reference
    doc = {
      "target" => { "type" => "string" },
      "user" => { "$ref" => "#/target" },
    }
    ref = dereference(doc)["user"]
    assert_kind_of JekyllOpenAPI::Reference, ref
    assert ref.reference?
    assert_equal({ "type" => "string" }, ref.resolve)
    assert_empty @logger.messages
  end

  def test_reference_preserves_component_name
    doc = { "components" => { "schemas" => { "Pet" => { "type" => "object" } } },
            "pet" => { "$ref" => "#/components/schemas/Pet" } }
    assert_equal "Pet", dereference(doc)["pet"].name
  end

  def test_reference_delegates_reads_to_target
    doc = {
      "target" => { "type" => "string", "pattern" => "x" },
      "user" => { "$ref" => "#/target" },
    }
    ref = dereference(doc)["user"]
    assert_equal "string", ref["type"]
    assert ref.key?("pattern")
    assert_equal "x", ref.dig("pattern")
  end

  def test_resolves_nested_refs
    doc = {
      "a" => { "$ref" => "#/b" },
      "b" => { "inner" => { "$ref" => "#/c" } },
      "c" => "leaf",
    }
    a = dereference(doc)["a"]
    assert_equal "leaf", a["inner"].resolve
  end

  def test_reused_ref_resolves_to_one_shared_object
    doc = {
      "components" => { "schemas" => { "Money" => { "type" => "object" } } },
      "invoice" => { "properties" => {
        "subtotal" => { "$ref" => "#/components/schemas/Money" },
        "tax" => { "$ref" => "#/components/schemas/Money" },
      } },
    }
    props = dereference(doc)["invoice"]["properties"]
    # Diamond reuse: both refs resolve to the very same object, not deep copies.
    assert_same props["subtotal"].resolve, props["tax"].resolve
  end

  def test_self_referential_schema_links_without_looping
    doc = {
      "components" => { "schemas" => {
        "Node" => {
          "type" => "object",
          "properties" => { "next" => { "$ref" => "#/components/schemas/Node" } },
        },
      } },
    }
    node = dereference(doc).dig("components", "schemas", "Node")
    # Linking terminates; following the ref yields the same node again, lazily.
    inner = node.dig("properties", "next")
    assert_kind_of JekyllOpenAPI::Reference, inner
    assert_same node, inner.resolve
    assert_empty @logger.messages
  end

  def test_unresolvable_ref_warns_only_when_followed
    ref = dereference({ "a" => { "$ref" => "#/nope" } })["a"]
    assert_empty @logger.messages, "must not warn until the ref is followed"
    assert_nil ref.resolve
    assert_equal "#/nope", ref["$ref"]
    assert @logger.messages.any? { |m| m.include?("unresolvable") }
  end

  def test_external_ref_warns_only_when_followed
    ref = dereference({ "a" => { "$ref" => "other.yml#/thing" } })["a"]
    assert ref.external?
    assert_empty @logger.messages
    assert_nil ref.resolve
    assert @logger.messages.any? { |m| m.include?("external") }
  end

  def test_reference_serializes_back_to_a_ref_node
    ref = dereference({ "target" => { "type" => "string" }, "a" => { "$ref" => "#/target" } })["a"]
    # Finite even for recursive schemas: jsonify round-trips to the $ref, it does
    # not expand (and possibly loop through) the target.
    assert_equal '{"$ref":"#/target"}', ref.to_json
  end

  def test_sibling_summary_overrides_target
    doc = {
      "target" => { "type" => "string", "summary" => "original" },
      "a" => { "$ref" => "#/target", "summary" => "override" },
    }
    a = dereference(doc)["a"]
    assert_equal "override", a["summary"]
    assert_equal "string", a["type"]
  end

  def test_petstore_refs_are_navigable_and_named
    result = dereference(load_fixture("petstore.yml"))
    schema = result.dig("paths", "/pets", "get", "responses", "200", "content", "application/json", "schema")
    items = schema["items"]
    assert_kind_of JekyllOpenAPI::Reference, items
    assert_equal "Pet", items.name
    assert_equal "object", items["type"]
    assert_equal "pet", items.dig("xml", "name")
    assert_empty @logger.messages
  end
end
