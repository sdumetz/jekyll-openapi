require_relative "helper"

##
# Exercises the Filestore fixture, a WebDAV-flavored OpenAPI 3.2 spec that
# mirrors the shape of a real deployment (the eCorpus API). Where Petstore
# stays a pristine 3.1 happy path, this fixture stresses the corners a
# production document needs to survive: component-level `$ref` reuse of
# parameters/responses/headers, WebDAV methods both as 3.2
# `additionalOperations` and as legacy `x-` extension methods, 3.2 tag
# summaries, namespaced XML, and `additionalProperties` maps. If any of these
# regress, the gem would break on deployment.
class TestFilestore < Minitest::Test
  def setup
    @logger = CollectingLogger.new
    @doc = JekyllOpenAPI::Document.load_file(fixture_path("filestore.yml"), logger: @logger)
  end

  def operation(id)
    @doc.operations.find { |op| op["operation"]["operationId"] == id }
  end

  def test_document_parses_without_warnings
    refute_empty @doc.tags
    refute_empty @doc.operations
    assert_empty @logger.messages
  end

  def test_extension_methods_are_enumerated
    webdav = @doc.operations.select { |op| op["raw_method"].start_with?("x-") }
    assert_equal %w[mkcol propfind], webdav.map { |op| op["method"] }.uniq.sort
    propfind = operation("propfindDocuments")
    assert_equal "propfind", propfind["method"]
    assert_equal "x-propfind", propfind["raw_method"]
  end

  def test_additional_operations_are_enumerated
    # OpenAPI 3.2 `additionalOperations`: WebDAV methods keyed by their
    # (uppercase) HTTP method name, normalized like any other operation and
    # inheriting the path-level `$ref`'d parameters.
    copy = operation("copyFile")
    assert_equal "copy", copy["method"]
    assert_equal "COPY", copy["raw_method"]
    assert_equal "/documents/{docId}/{filePath:.*}", copy["path"]
    assert_equal %w[docId filePath], copy["grouped_parameters"]["path"].map { |p| p["name"] }.sort
    assert_equal "move", operation("moveFile")["method"]
  end

  def test_querystring_parameter_is_grouped
    # OpenAPI 3.2 `in: querystring`: the whole query string as one
    # content-based parameter, surfaced under its own location group.
    stats = operation("getStats")
    querystring = stats["grouped_parameters"]["querystring"]
    assert_equal ["window"], querystring.map { |p| p["name"] }
    schema = querystring.first.dig("content", "application/x-www-form-urlencoded", "schema")
    assert_equal %w[from to], schema["properties"].keys.sort
    assert_empty @logger.messages
  end

  def test_tag_summary_passes_through
    # OpenAPI 3.2 Tag Object `summary` is plain data on the tag hash; tags
    # must pass through untouched so templates can read it.
    assert_equal %w[Documents Administration],
      @doc.tags.map { |t| t["summary"] }
  end

  def test_every_tag_has_operations
    @doc.operations_by_tag.each do |tag, ops|
      refute_empty ops, "tag #{tag} has no operations"
    end
  end

  def test_component_parameter_refs_are_resolved
    # Both path parameters come from #/components/parameters and are inherited
    # by the operation through the path item.
    get_file = operation("getFile")
    names = get_file["parameters"].map { |p| p["name"] }.sort
    assert_equal %w[docId filePath], names
    doc_id = get_file["parameters"].find { |p| p["name"] == "docId" }
    assert doc_id["required"]
    # docId's schema is itself a $ref to the Uid schema.
    assert_equal '^\d+$', doc_id.dig("schema", "pattern")
  end

  def test_response_and_header_refs_are_resolved
    list = operation("listDocuments")
    ok = list.dig("operation", "responses", "200")
    assert_equal "string", ok.dig("headers", "Etag", "schema", "type")
    assert_equal "date-time", ok.dig("headers", "Last-Modified", "schema", "format")
    # The 401 response is a $ref into components/responses.
    error = list.dig("operation", "responses", "401")
    assert error.dig("content", "application/json", "schema", "properties").key?("code")
  end

  def test_additional_properties_map_renders
    patch = operation("patchDocument")
    schema = patch.dig("operation", "requestBody", "content", "application/json", "schema")
    rendered = JekyllOpenAPI::SchemaRenderer::TypeScript.render(schema, logger: @logger)
    # permissions is a map of user id => AccessType enum.
    assert_includes rendered, '[string]?: "none"|"read"|"write"|"admin"'
    assert_empty @logger.messages
  end

  def test_namespaced_xml_renders
    propfind = operation("propfindDocuments")
    schema = propfind.dig("operation", "responses", "200", "content", "application/xml", "schema")
    rendered = JekyllOpenAPI::SchemaRenderer::XML.render(schema, logger: @logger)
    assert_includes rendered, '<D:multistatus xmlns:D="DAV:">'
    assert_includes rendered, "<D:href>"
    assert_empty @logger.messages
  end

  def test_object_model_exposes_components_without_raw_digging
    assert_equal %w[AccessType Document DavResponse Multistatus Uid].sort, @doc.schemas.keys.sort
    assert_equal %w[bearer session].sort, @doc.security_schemes.keys.sort
    assert_equal "apiKey", @doc.security_schemes.dig("session", "type")
    assert_equal ["https://files.example.com"], @doc.servers.map { |s| s["url"] }
    assert_equal [{ "session" => [] }], @doc.security
  end

  def test_named_schemas_keep_their_references_for_linking
    # The Document schema references Uid/AccessType by name; those stay as
    # References so a "Models" page can cross-link instead of inlining.
    access = @doc.schemas.dig("Document", "properties", "access")
    assert_kind_of JekyllOpenAPI::Reference, access
    assert_equal "AccessType", access.name
  end

  def test_html_schema_links_named_components
    # The Document schema links its named sub-types rather than inlining them.
    html = JekyllOpenAPI::SchemaRenderer::HTML.render(@doc.schemas["Document"], logger: @logger)
    assert_includes html, 'href="#schema-AccessType"'
    assert_includes html, 'href="#schema-Uid"'
    assert_empty @logger.messages
  end

  def test_every_named_schema_renders_to_html_for_a_models_section
    # A Models page anchors each definition with id == its link target.
    @doc.schemas.each do |name, schema|
      anchor = JekyllOpenAPI::SchemaRenderer::HTML.anchor(name)
      assert_equal "schema-#{name}", anchor
      refute_empty JekyllOpenAPI::SchemaRenderer::HTML.render(schema, logger: @logger), "empty HTML for #{name}"
    end
    assert_empty @logger.messages
  end

  ##
  # The whole point of the fixture: every schema reachable through the document
  # renders to something non-empty, with no warnings, the way it would when the
  # site is actually built.
  def test_all_content_schemas_render
    ts = JekyllOpenAPI::SchemaRenderer::TypeScript.new(logger: @logger)
    xml = JekyllOpenAPI::SchemaRenderer::XML.new(logger: @logger)
    count = 0
    each_content_schema do |content_type, schema|
      count += 1
      renderer = content_type == "application/xml" ? xml : ts
      refute_empty renderer.render(schema), "empty render for #{content_type}: #{schema.inspect}"
    end
    assert count > 0, "no schemas found in spec"
    assert_empty @logger.messages
  end

  private

  def each_content_schema
    @doc.operations.each do |op|
      contents = []
      contents += (op.dig("operation", "requestBody", "content") || {}).to_a
      (op["operation"]["responses"] || {}).each_value do |response|
        contents += (response["content"] || {}).to_a
      end
      contents.each do |content_type, content|
        yield content_type, content["schema"] if content&.dig("schema")
      end
    end
  end
end
