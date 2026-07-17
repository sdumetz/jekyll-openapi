require_relative "helper"

class TestDocument < Minitest::Test
  def setup
    @logger = CollectingLogger.new
    @doc = JekyllOpenAPI::Document.new(load_fixture("petstore.yml"), logger: @logger)
  end

  def test_load_file
    doc = JekyllOpenAPI::Document.load_file(fixture_path("petstore.yml"))
    assert_equal "Petstore", doc.info["title"]
  end

  def test_tags
    assert_equal %w[pets store], @doc.tags.map { |t| t["name"] }
  end

  def test_operations_enumerates_all
    assert_equal %w[listPets createPet purgePet getInventory],
      @doc.operations.map { |op| op["operation"]["operationId"] }
  end

  def test_operations_filtered_by_tag
    assert_equal %w[getInventory],
      @doc.operations(tag: "store").map { |op| op["operation"]["operationId"] }
  end

  def test_extension_method_normalized
    purge = @doc.operations.find { |op| op["operation"]["operationId"] == "purgePet" }
    assert_equal "purge", purge["method"]
    assert_equal "x-purge", purge["raw_method"]
    assert_equal "/pets/{petId}", purge["path"]
  end

  def test_path_item_fields_are_not_operations
    paths = @doc.operations.map { |op| op["raw_method"] }
    refute_includes paths, "parameters"
    refute_includes paths, "summary"
  end

  def test_path_level_parameters_are_inherited
    list = @doc.operations.find { |op| op["operation"]["operationId"] == "listPets" }
    names = list["parameters"].map { |p| p["name"] }.sort
    assert_equal %w[limit trace], names
  end

  def test_operation_parameter_overrides_path_parameter
    create = @doc.operations.find { |op| op["operation"]["operationId"] == "createPet" }
    traces = create["parameters"].select { |p| p["name"] == "trace" }
    assert_equal 1, traces.length
    assert_equal "overrides the path-level trace parameter", traces.first["description"]
  end

  def test_grouped_parameters
    list = @doc.operations.find { |op| op["operation"]["operationId"] == "listPets" }
    grouped = list["grouped_parameters"]
    assert_equal %w[query querystring path header cookie].sort, grouped.keys.sort
    assert_equal ["limit"], grouped["query"].map { |p| p["name"] }
    assert_equal ["trace"], grouped["header"].map { |p| p["name"] }
    assert_equal [], grouped["path"]
  end

  def test_operations_by_tag
    by_tag = @doc.operations_by_tag
    assert_equal %w[pets store], by_tag.keys
    assert_equal 3, by_tag["pets"].length
  end

  def test_operations_are_dereferenced
    create = @doc.operations.find { |op| op["operation"]["operationId"] == "createPet" }
    schema = create.dig("operation", "requestBody", "content", "application/json", "schema")
    assert_equal "object", schema["type"]
  end

  def test_vendor_extension_is_not_an_operation
    # A hash-valued `x-` field that is vendor metadata (no Operation Object)
    # must not surface as a phantom operation next to the real one.
    doc = JekyllOpenAPI::Document.new({
      "paths" => { "/things" => {
        "x-codegen" => { "model" => "Thing", "package" => "com.acme" },
        "get" => { "operationId" => "listThings", "responses" => { "200" => { "description" => "ok" } } },
      } },
    }, logger: @logger)
    assert_equal %w[listThings], doc.operations.map { |op| op["operation"]["operationId"] }
  end

  def test_extension_method_carrying_an_operation_is_kept
    doc = JekyllOpenAPI::Document.new({
      "paths" => { "/things/{id}" => {
        "x-purge" => { "operationId" => "purgeThing", "responses" => { "204" => { "description" => "gone" } } },
      } },
    }, logger: @logger)
    op = doc.operations.first
    assert_equal "purge", op["method"]
    assert_equal "x-purge", op["raw_method"]
    assert_equal "purgeThing", op["operation"]["operationId"]
  end

  def test_referenced_path_item_is_enumerated
    # A path whose item is a $ref must still contribute its operations, the way
    # the old inlining model did (regression guard for the lazy Reference model).
    doc = JekyllOpenAPI::Document.new({
      "components" => { "pathItems" => { "Foo" => {
        "get" => { "operationId" => "getFoo", "responses" => { "200" => { "description" => "ok" } } },
      } } },
      "paths" => { "/foo" => { "$ref" => "#/components/pathItems/Foo" } },
    }, logger: @logger)
    assert_equal %w[getFoo], doc.operations.map { |op| op["operation"]["operationId"] }
    assert_equal "/foo", doc.operations.first["path"]
    assert_empty @logger.messages
  end
end

class TestParameters < Minitest::Test
  def test_group_warns_on_invalid_location
    logger = CollectingLogger.new
    grouped = JekyllOpenAPI::Parameters.group([{ "name" => "bad", "in" => "body" }], logger: logger)
    assert_equal [], grouped["query"]
    assert logger.messages.any? { |m| m.include?("body") }
  end

  def test_group_handles_nil
    grouped = JekyllOpenAPI::Parameters.group(nil)
    assert_equal %w[query querystring path header cookie].sort, grouped.keys.sort
    assert grouped.values.all?(&:empty?)
  end

  def test_group_accepts_querystring_location
    # OpenAPI 3.2: `in: querystring` is a real location, not a mistake to drop.
    logger = CollectingLogger.new
    grouped = JekyllOpenAPI::Parameters.group(
      [{ "name" => "filter", "in" => "querystring" }], logger: logger
    )
    assert_equal ["filter"], grouped["querystring"].map { |p| p["name"] }
    assert_empty logger.messages
  end

  def test_group_warns_when_querystring_mixed_with_query
    # The 3.2 spec forbids combining them; warn but keep both so the docs
    # still show everything the author wrote.
    logger = CollectingLogger.new
    grouped = JekyllOpenAPI::Parameters.group([
      { "name" => "limit", "in" => "query" },
      { "name" => "filter", "in" => "querystring" },
    ], logger: logger)
    assert_equal ["limit"], grouped["query"].map { |p| p["name"] }
    assert_equal ["filter"], grouped["querystring"].map { |p| p["name"] }
    assert logger.messages.any? { |m| m.include?("querystring") }
  end

  def test_merge_querystring_overrides_on_location_alone
    # A querystring parameter's name is not used in serialization and only one
    # may describe the query string, so an operation-level one replaces a
    # path-level one even under a different name.
    merged = JekyllOpenAPI::Parameters.merge(
      [{ "name" => "window", "in" => "querystring" }],
      [{ "name" => "filter", "in" => "querystring" }]
    )
    assert_equal [%w[filter querystring]], merged.map { |p| [p["name"], p["in"]] }
  end
end
