# Examples

Complete, working usage examples for jekyll-openapi.

- [`ruby/`](ruby/README.md) — plain Ruby usage of the object model and
  renderers, no Liquid involved, including the runnable
  [`list_operations.rb`](ruby/list_operations.rb) script
  (`ruby list_operations.rb path/to/openapi.yml`).
- [`jekyll/api-doc.html`](jekyll/api-doc.html) — a full API reference page:
  tag index, operations grouped by tag, parameter tables, request/response
  schemas. HTML structure and CSS classes are yours to restyle.
- [`jekyll/_includes/oapi/schema.html`](jekyll/_includes/oapi/schema.html) —
  reusable include that picks the XML or TypeScript renderer based on the
  content type.

The Jekyll examples assume the gem is enabled site-wide (see
[Jekyll integration](../README.md#jekyll-integration): `Gemfile` plus a
`plugins:` entry, no `_plugins/` file needed) and that the spec is stored as
a data file (`_data/openapi.yml`, hence `site.data.openapi`), but any
Hash-producing source works.
