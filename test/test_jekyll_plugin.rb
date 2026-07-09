require_relative "helper"

# Track the require result rather than `defined?(Liquid)`: a failed load can
# leave the Liquid constant partially defined, which would wrongly enter the
# block below and crash instead of skipping.
liquid_available =
  begin
    require "liquid"
    true
  rescue LoadError
    warn "liquid gem not available, skipping Jekyll plugin adapter tests"
    false
  end

if liquid_available
  # Minimal stand-in for the parts of Jekyll the adapter touches
  module Jekyll
    class << self
      attr_accessor :logged

      def logger
        @logger ||= Object.new.tap do |l|
          def l.warn(topic, message) = Jekyll.logged = [topic, message]
        end
      end
    end
  end

  require_relative "../lib/jekyll-openapi"

  # captured before any test teardown can reset the global logger
  LOGGER_AFTER_REQUIRE = JekyllOpenAPI.logger

  class TestJekyllPlugin < Minitest::Test
    def teardown
      JekyllOpenAPI.logger = nil
    end

    def test_registers_filters_with_liquid
      JekyllOpenAPI::JekyllPlugin.register
      schema = { "type" => "string", "enum" => %w[a b] }
      output = Liquid::Template.parse("{{ schema | oapi_schema }}").render("schema" => schema)
      assert_equal '"a"|"b"', output
    end

    def test_html_schema_filter_links_named_refs
      JekyllOpenAPI::JekyllPlugin.register
      doc = {
        "components" => { "schemas" => { "Pet" => { "type" => "object" } } },
        "schema" => { "type" => "object", "properties" => { "pet" => { "$ref" => "#/components/schemas/Pet" } } },
      }
      linked = JekyllOpenAPI::Dereferencer.new(doc).dereference
      out = Liquid::Template.parse("{{ schema | oapi_html_schema }}").render("schema" => linked["schema"])
      assert_includes out, 'href="#schema-Pet">Pet</a>'
      anchor = Liquid::Template.parse("{{ 'Pet' | oapi_schema_anchor }}").render
      assert_equal "schema-Pet", anchor
    end

    # Confirms the real Jekyll path: our filter picks up a `markdownify` filter
    # registered on the same Liquid environment (as Jekyll's is).
    module FakeMarkdownFilter
      def markdownify(input) = "<p>md:#{input}</p>"
    end

    def test_html_schema_renders_markdown_descriptions_via_sibling_filter
      JekyllOpenAPI::JekyllPlugin.register
      if defined?(::Liquid::Environment)
        ::Liquid::Environment.default.register_filter(FakeMarkdownFilter)
      else
        ::Liquid::Template.register_filter(FakeMarkdownFilter)
      end
      schema = { "type" => "string", "description" => "hello *world*" }
      out = Liquid::Template.parse("{{ schema | oapi_html_schema }}").render("schema" => schema)
      assert_includes out, '<div class="oapi-desc"><p>md:hello *world*</p></div>'
    end

    def test_references_are_transparent_to_liquid_templates
      JekyllOpenAPI::JekyllPlugin.register
      doc = {
        "components" => { "schemas" => { "Pet" => { "type" => "object", "title" => "A pet" } } },
        "paths" => { "/pets" => { "get" => {
          "responses" => { "200" => { "content" => { "application/json" => {
            "schema" => { "$ref" => "#/components/schemas/Pet" },
          } } } },
        } } },
      }
      # Walk down to a $ref'd schema in a plain Liquid template and read a field
      # off it: the Reference must behave like the resolved hash.
      template = "{% assign op = doc | oapi_operations | first %}" \
        "{{ op.operation.responses['200'].content['application/json'].schema.title }}"
      assert_equal "A pet", Liquid::Template.parse(template).render("doc" => doc)
    end

    def test_entry_point_installed_logger_adapter
      # lib/jekyll-openapi.rb was required with ::Jekyll defined, so the
      # adapter must have replaced the default stderr logger
      assert_instance_of JekyllOpenAPI::JekyllPlugin::LoggerAdapter, LOGGER_AFTER_REQUIRE
    end

    def test_warnings_route_to_jekyll_logger
      JekyllOpenAPI::JekyllPlugin.register
      JekyllOpenAPI.logger.warn("something odd")
      assert_equal ["OpenAPI:", "something odd"], Jekyll.logged
    end
  end
end
