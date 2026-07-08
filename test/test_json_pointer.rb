require_relative "helper"

class TestJSONPointer < Minitest::Test
  DOC = {
    "a" => { "b" => [{ "c" => 42 }] },
    "x/y" => "slash",
    "x~y" => "tilde",
    "" => "empty",
  }.freeze

  def test_resolves_nested_path
    assert_equal 42, JekyllOpenAPI::JSONPointer.resolve(DOC, "/a/b/0/c")
  end

  def test_empty_pointer_returns_document
    assert_equal DOC, JekyllOpenAPI::JSONPointer.resolve(DOC, "")
  end

  def test_unescapes_slash_and_tilde
    assert_equal "slash", JekyllOpenAPI::JSONPointer.resolve(DOC, "/x~1y")
    assert_equal "tilde", JekyllOpenAPI::JSONPointer.resolve(DOC, "/x~0y")
  end

  def test_missing_key_returns_nil
    assert_nil JekyllOpenAPI::JSONPointer.resolve(DOC, "/a/missing/deep")
  end

  def test_non_numeric_array_index_returns_nil
    assert_nil JekyllOpenAPI::JSONPointer.resolve(DOC, "/a/b/x")
  end

  def test_deep_pointers_are_not_truncated
    levels = (1..12).map { |i| "l#{i}" }
    deep = levels.reverse.reduce("bottom") { |acc, key| { key => acc } }
    assert_equal "bottom", JekyllOpenAPI::JSONPointer.resolve(deep, "/" + levels.join("/"))
  end
end
