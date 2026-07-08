require_relative "helper"

class TestDereferencer < Minitest::Test
  def setup
    @logger = CollectingLogger.new
  end

  def dereference(doc)
    JekyllOpenAPI::Dereferencer.new(doc, logger: @logger).dereference
  end

  def test_resolves_simple_ref
    doc = {
      "target" => { "type" => "string" },
      "user" => { "$ref" => "#/target" },
    }
    assert_equal({ "type" => "string" }, dereference(doc)["user"])
    assert_empty @logger.messages
  end

  def test_resolves_nested_refs
    doc = {
      "a" => { "$ref" => "#/b" },
      "b" => { "inner" => { "$ref" => "#/c" } },
      "c" => "leaf",
    }
    assert_equal({ "inner" => "leaf" }, dereference(doc)["a"])
  end

  def test_circular_ref_terminates_and_warns
    doc = {
      "node" => {
        "type" => "object",
        "properties" => { "next" => { "$ref" => "#/node" } },
      },
    }
    result = dereference(doc)
    assert_equal({ "$ref" => "#/node" }, result.dig("node", "properties", "next", "properties", "next"))
    assert @logger.messages.any? { |m| m.include?("circular") }
  end

  def test_unresolvable_ref_left_in_place
    doc = { "a" => { "$ref" => "#/nope" } }
    assert_equal({ "$ref" => "#/nope" }, dereference(doc)["a"])
    assert @logger.messages.any? { |m| m.include?("unresolvable") }
  end

  def test_external_ref_left_in_place
    doc = { "a" => { "$ref" => "other.yml#/thing" } }
    assert_equal({ "$ref" => "other.yml#/thing" }, dereference(doc)["a"])
    assert @logger.messages.any? { |m| m.include?("external") }
  end

  def test_sibling_summary_overrides_target
    doc = {
      "target" => { "type" => "string", "summary" => "original" },
      "a" => { "$ref" => "#/target", "summary" => "override" },
    }
    assert_equal "override", dereference(doc)["a"]["summary"]
    assert_equal "string", dereference(doc)["a"]["type"]
  end

  def test_petstore_fully_dereferenced
    result = dereference(load_fixture("petstore.yml"))
    schema = result.dig("paths", "/pets", "get", "responses", "200", "content", "application/json", "schema")
    assert_equal "object", schema.dig("items", "type")
    assert_equal "pet", schema.dig("items", "xml", "name")
    assert_empty @logger.messages
  end
end
