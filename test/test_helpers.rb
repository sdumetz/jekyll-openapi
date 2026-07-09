require_relative "helper"

class TestAnchors < Minitest::Test
  def test_operation_uses_operation_id
    op = { "path" => "/pets/{id}", "method" => "get", "operation" => { "operationId" => "getPet" } }
    assert_equal "getpet", JekyllOpenAPI::Anchors.operation(op)
  end

  def test_operation_falls_back_to_method_and_path
    op = { "path" => "/pets/{id}", "method" => "get", "operation" => {} }
    assert_equal "get-pets-id", JekyllOpenAPI::Anchors.operation(op)
  end

  def test_operation_accepts_bare_id
    assert_equal "getpet", JekyllOpenAPI::Anchors.operation("getPet")
  end

  def test_tag_from_object_or_name
    assert_equal "user-management", JekyllOpenAPI::Anchors.tag({ "name" => "User Management" })
    assert_equal "scenes", JekyllOpenAPI::Anchors.tag("scenes")
  end
end

class TestContentType < Minitest::Test
  def test_xml_family
    %w[application/xml text/xml application/rss+xml].each do |ct|
      assert JekyllOpenAPI::ContentType.xml?(ct), "#{ct} should be xml"
      assert_equal "xml", JekyllOpenAPI::ContentType.representation(ct)
    end
    assert JekyllOpenAPI::ContentType.xml?("application/xml; charset=utf-8")
  end

  def test_json_text_binary
    assert_equal "json", JekyllOpenAPI::ContentType.representation("application/json")
    assert_equal "json", JekyllOpenAPI::ContentType.representation("application/ld+json")
    assert_equal "text", JekyllOpenAPI::ContentType.representation("text/plain")
    assert_equal "binary", JekyllOpenAPI::ContentType.representation("application/zip")
    refute JekyllOpenAPI::ContentType.xml?("application/json")
  end
end

class TestHeaders < Minitest::Test
  def test_lists_headers_with_defaults
    response = {
      "headers" => {
        "Etag" => { "description" => "cache tag", "schema" => { "type" => "string" } },
        "X-Rate" => { "required" => true, "schema" => { "type" => "integer" } },
      },
    }
    result = JekyllOpenAPI::Headers.list(response)
    assert_equal %w[Etag X-Rate], result.map { |h| h["name"] }
    assert_equal "cache tag", result[0]["description"]
    assert_equal false, result[0]["required"]
    assert_equal true, result[1]["required"]
  end

  def test_no_headers_returns_empty
    assert_empty JekyllOpenAPI::Headers.list({ "description" => "no headers here" })
    assert_empty JekyllOpenAPI::Headers.list(nil)
  end

  def test_referenced_header_resolves
    doc = JekyllOpenAPI::Dereferencer.new({
      "components" => { "headers" => { "Etag" => { "description" => "shared etag" } } },
      "response" => { "headers" => { "Etag" => { "$ref" => "#/components/headers/Etag" } } },
    }).dereference
    result = JekyllOpenAPI::Headers.list(doc["response"])
    assert_equal "shared etag", result.first["description"]
  end
end
