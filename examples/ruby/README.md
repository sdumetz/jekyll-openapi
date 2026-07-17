# Ruby API

`jekyll-openapi` is a Jekyll plugin, but it is a plain Ruby library first: the
object model and schema renderers work without Jekyll or Liquid. This is the
reference for that direct usage. For the Jekyll/Liquid path, see the
[top-level README](../../README.md).

`require "jekyll_openapi"` outside Jekyll gives you the plain library, with a
stderr logger and no Liquid filter registration. The Jekyll adapter lives in
its own file (`jekyll_openapi/jekyll_plugin.rb`) and only loads when Jekyll is
present.

## Runnable example

[`list_operations.rb`](list_operations.rb) prints a summary of every operation
in a document, with request/response schemas rendered as TypeScript-like text.
Run it against any spec:

```sh
ruby list_operations.rb path/to/openapi.yml
```

With no argument it falls back to the bundled `test/fixtures/petstore.yml`.

## The document

```ruby
require "jekyll_openapi"

doc = JekyllOpenAPI::Document.load_file("openapi.yml")   # YAML or JSON
# or: JekyllOpenAPI::Document.new(parsed_hash)

doc.info                  # Info object
doc.tags                  # Tag list, declaration order
doc.dereferenced          # full document, local $refs resolved (circular-safe)

doc.operations            # flat list of every operation
doc.operations(tag: "pets")
doc.operations_by_tag     # { "pets" => [...], ... }
```

Each operation entry is a plain string-keyed Hash, so it traverses naturally in
Ruby as well as in Liquid:

| key                    | content                                              |
|------------------------|------------------------------------------------------|
| `"path"`               | `"/pets/{petId}"`                                    |
| `"method"`             | normalized method, `x-` prefix stripped (`"mkcol"`)  |
| `"raw_method"`         | the literal key (`"x-mkcol"`)                        |
| `"operation"`          | the Operation object, dereferenced                   |
| `"parameters"`         | path-level + operation-level parameters, merged (operation wins on same name/location) |
| `"grouped_parameters"` | same, grouped: `{"query" => [...], "querystring" => [...], "path" => [...], "header" => [...], "cookie" => [...]}` |

## Schema renderers

```ruby
JekyllOpenAPI::SchemaRenderer::TypeScript.render(schema)
# => "{\n  name: \"string\"\n  age?: integer\n}"

JekyllOpenAPI::SchemaRenderer::XML.render(schema)
# => "<pet id=\"integer\">\n  <name>doggie</name>\n</pet>"
```

## Liquid filters outside Jekyll

The filters are registered automatically under Jekyll. In a plain Liquid setup,
register them yourself:

```ruby
Liquid::Template.register_filter(JekyllOpenAPI::Filters)
```

The available filters, and templates that use them, are documented in the
[top-level README](../../README.md#liquid-filters).

## Error handling

The library never raises on malformed input: it warns through
`JekyllOpenAPI.logger` — any object responding to `#warn(message)`, stderr by
default — and degrades gracefully. Unresolvable, external, and circular `$ref`s
are left in place; invalid schemas render as `""`.
</content>
