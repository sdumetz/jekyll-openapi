require "minitest/autorun"
require_relative "../lib/jekyll_openapi"

# Captures warnings for assertions instead of printing them
class CollectingLogger
  attr_reader :messages

  def initialize
    @messages = []
  end

  def warn(message)
    @messages << message
  end
end

def fixture_path(name)
  File.join(__dir__, "fixtures", name)
end

def load_fixture(name)
  YAML.safe_load_file(fixture_path(name), aliases: true)
end
