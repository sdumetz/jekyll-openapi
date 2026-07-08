require_relative "helper"

##
# Runs the whole pipeline against the eCorpus API definition when available
# (i.e. when developing inside the eCorpus_doc repository). Skipped otherwise
# so the gem's test suite stays standalone.
class TestECorpusIntegration < Minitest::Test
  SPEC_PATH = File.expand_path("../../_data/openapi.yml", __dir__)

  def setup
    skip "eCorpus spec not available" unless File.exist?(SPEC_PATH)
    @logger = CollectingLogger.new
    @doc = JekyllOpenAPI::Document.load_file(SPEC_PATH, logger: @logger)
  end

  def test_document_parses_cleanly
    refute_empty @doc.tags
    refute_empty @doc.operations
    assert_empty @logger.messages
  end

  def test_every_tag_has_operations
    @doc.operations_by_tag.each do |tag, ops|
      refute_empty ops, "tag #{tag} has no operations"
    end
  end

  def test_all_schemas_render
    ts = JekyllOpenAPI::SchemaRenderer::TypeScript.new(logger: @logger)
    xml = JekyllOpenAPI::SchemaRenderer::XML.new(logger: @logger)
    count = 0
    each_content_schema do |content_type, schema|
      count += 1
      if content_type == "application/xml"
        refute_empty xml.render(schema), "empty XML render for #{schema.inspect}"
      else
        refute_empty ts.render(schema), "empty render for #{schema.inspect}"
      end
    end
    assert count > 0, "no schemas found in spec"
    assert_empty @logger.messages
  end

  private

  def each_content_schema(&block)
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
