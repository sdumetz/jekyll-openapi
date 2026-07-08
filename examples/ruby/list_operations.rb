#!/usr/bin/env ruby
##
# Prints a summary of every operation in an OpenAPI document,
# with request/response schemas rendered as TypeScript-like text.
#
# Usage: ruby list_operations.rb [path/to/openapi.yml]
require_relative "../../lib/jekyll_openapi"

path = ARGV[0] || File.expand_path("../../test/fixtures/petstore.yml", __dir__)
doc = JekyllOpenAPI::Document.load_file(path)

puts "# #{doc.info["title"]} v#{doc.info["version"]}"

doc.operations_by_tag.each do |tag, operations|
  puts "\n## #{tag}"
  operations.each do |op|
    puts "\n#{op["method"].upcase} #{op["path"]}  (#{op["operation"]["operationId"]})"

    op["grouped_parameters"].each do |location, params|
      params.each do |param|
        puts "  #{location} param: #{param["name"]}#{param["required"] ? " (required)" : ""}"
      end
    end

    (op.dig("operation", "requestBody", "content") || {}).each do |content_type, content|
      puts "  body (#{content_type}):"
      puts JekyllOpenAPI::SchemaRenderer::TypeScript.render(content["schema"]).gsub(/^/, "    ")
    end

    (op["operation"]["responses"] || {}).each do |code, response|
      puts "  #{code}: #{response["description"]&.lines&.first&.strip}"
    end
  end
end
