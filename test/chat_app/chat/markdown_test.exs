defmodule ChatApp.Chat.MarkdownTest do
  use ExUnit.Case, async: true

  alias ChatApp.Chat.Markdown

  describe "render/1" do
    test "returns empty string for nil" do
      assert Markdown.render(nil) == ""
    end

    test "returns empty string for empty string" do
      assert Markdown.render("") == ""
    end

    test "renders bold text" do
      assert Markdown.render("**bold**") =~ "<strong>bold</strong>"
    end

    test "renders italic text" do
      assert Markdown.render("*italic*") =~ "<em>italic</em>"
    end

    test "renders strikethrough" do
      assert Markdown.render("~~deleted~~") =~ "<del>deleted</del>"
    end

    test "renders inline code" do
      assert Markdown.render("`code`") =~ "<code"
      assert Markdown.render("`code`") =~ "code</code>"
    end

    test "renders code blocks" do
      input = "```\nsome code\n```"
      result = Markdown.render(input)
      assert result =~ "<pre>"
      assert result =~ "<code>"
      assert result =~ "some code"
    end

    test "strips script tags for XSS prevention" do
      result = Markdown.render("<script>alert('xss')</script>")
      refute result =~ "<script"
      refute result =~ "</script>"
    end

    test "strips disallowed HTML tags" do
      result = Markdown.render("<div>content</div>")
      refute result =~ "<div>"
    end

    test "preserves plain text" do
      assert Markdown.render("hello world") =~ "hello world"
    end
  end
end
