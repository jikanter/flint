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

    test "renders lists" do
      result = Markdown.render("- item one\n- item two")
      assert result =~ "<ul>"
      assert result =~ "<li>"
      assert result =~ "item one"
    end

    test "allows br tags" do
      result = Markdown.render("line one  \nline two")
      assert result =~ "line one"
      assert result =~ "line two"
    end
  end

  describe "spoiler tags" do
    test "renders ||text|| as spoiler span" do
      result = Markdown.render("hello ||secret|| world")
      assert result =~ ~s(class="spoiler")
      assert result =~ "secret"
    end

    test "renders multiple spoilers" do
      result = Markdown.render("||one|| and ||two||")
      assert length(String.split(result, ~s(class="spoiler"))) == 3
    end

    test "does not render spoiler inside inline code" do
      result = Markdown.render("`||not a spoiler||`")
      refute result =~ ~s(class="spoiler")
    end

    test "spoiler with plain text content" do
      result = Markdown.render("||hidden text||")
      assert result =~ ~s(class="spoiler")
      assert result =~ "hidden text"
    end
  end

  describe "render_with_emojis/2" do
    test "replaces :name: with emoji img tags" do
      emojis = [%{name: "fire", image_path: "/uploads/emoji/fire.png"}]
      result = Markdown.render_with_emojis("hello :fire: world", emojis)

      assert result =~ ~s(<img src="/uploads/emoji/fire.png")
      assert result =~ ~s(alt=":fire:")
      assert result =~ "hello"
      assert result =~ "world"
    end

    test "replaces multiple different emojis" do
      emojis = [
        %{name: "fire", image_path: "/uploads/emoji/fire.png"},
        %{name: "wave", image_path: "/uploads/emoji/wave.png"}
      ]

      result = Markdown.render_with_emojis(":fire: and :wave:", emojis)
      assert result =~ ~s(src="/uploads/emoji/fire.png")
      assert result =~ ~s(src="/uploads/emoji/wave.png")
    end

    test "replaces same emoji used multiple times" do
      emojis = [%{name: "star", image_path: "/uploads/emoji/star.png"}]
      result = Markdown.render_with_emojis(":star: :star: :star:", emojis)

      count =
        result
        |> String.split(~s(src="/uploads/emoji/star.png"))
        |> length()
        |> Kernel.-(1)

      assert count == 3
    end

    test "does not replace unknown emoji names" do
      emojis = [%{name: "fire", image_path: "/uploads/emoji/fire.png"}]
      result = Markdown.render_with_emojis("hello :unknown: world", emojis)

      refute result =~ "<img"
      assert result =~ ":unknown:"
    end

    test "works with empty emoji list" do
      result = Markdown.render_with_emojis("hello :fire: world", [])
      assert result =~ ":fire:"
      refute result =~ "<img"
    end

    test "combines markdown and emoji rendering" do
      emojis = [%{name: "fire", image_path: "/uploads/emoji/fire.png"}]
      result = Markdown.render_with_emojis("**bold** :fire:", emojis)

      assert result =~ "<strong>bold</strong>"
      assert result =~ ~s(<img src="/uploads/emoji/fire.png")
    end

    test "emoji img tags have proper css classes" do
      emojis = [%{name: "test", image_path: "/img.png"}]
      result = Markdown.render_with_emojis(":test:", emojis)

      assert result =~ "inline-block"
      assert result =~ "w-5"
      assert result =~ "h-5"
    end
  end
end
