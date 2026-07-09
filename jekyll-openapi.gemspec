require_relative "lib/jekyll_openapi/version"

Gem::Specification.new do |spec|
  spec.name = "jekyll-openapi"
  spec.version = JekyllOpenAPI::VERSION
  spec.authors = ["Sebastien Dumetz"]
  spec.email = ["s.dumetz@holusion.com"]
  spec.summary = "OpenAPI 3.1 object model and schema renderers for Jekyll"
  spec.description = <<~DESC
    A (mostly) spec-compliant OpenAPI 3.1 toolkit for Jekyll and other
    Liquid-based static site generators: a navigable document model
    (dereferencing, operations, tags, parameters) and schema-to-text
    renderers (TypeScript-like, XML), exposed as Liquid filters.
    Self-registers when listed in a Jekyll site's plugins; usable as a
    plain library elsewhere. HTML rendering is left to the consumer.
  DESC
  spec.homepage = "https://github.com/sdumetz/jekyll-openapi"
  spec.license = "Apache-2.0"

  spec.required_ruby_version = ">= 3.0"
  # examples/ are documentation only — read them on GitHub; they're never
  # required at runtime, so they don't ship in the gem.
  spec.files = Dir["lib/**/*.rb", "README.md", "LICENSE*"]
  spec.require_paths = ["lib"]

  # Intentionally no runtime dependency: Filters is a plain module that
  # registers against the host's own liquid/jekyll installation.
  # base64 is required by Liquid but dropped from Ruby 3.4's default gems.
  spec.add_development_dependency "base64"
  spec.add_development_dependency "liquid", ">= 4.0"
  spec.add_development_dependency "minitest", "~> 5.0"
  spec.add_development_dependency "rake", "~> 13.0"
end
