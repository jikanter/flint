defmodule ChatAppWeb.HighlightMentionsTest do
  @moduledoc """
  Regression tests for highlight_mentions/2.

  Bug #20: Mention highlight used Discord blurple #dee0fc instead of Flint brand colors.
  Fix: Unmatched mentions use text-flint-ember; matched mentions use role-colored
  clickable links to /profile/:user_id.
  """
  use ExUnit.Case, async: true

  alias ChatAppWeb.ChatLive.Helpers, as: ChatLive

  describe "highlight_mentions/2 without members (unmatched)" do
    test "wraps @mentions in ember-styled spans" do
      result = ChatLive.highlight_mentions("hello @alice") |> Phoenix.HTML.safe_to_string()

      assert result =~ "text-flint-ember"
      assert result =~ "@alice"
    end

    test "does not use Discord blurple #dee0fc" do
      result = ChatLive.highlight_mentions("hello @alice") |> Phoenix.HTML.safe_to_string()

      refute result =~ "#dee0fc"
      refute result =~ "dee0fc"
    end

    test "renders as span (not link) when no members provided" do
      result = ChatLive.highlight_mentions("hello @alice") |> Phoenix.HTML.safe_to_string()

      assert result =~ "<span"
      refute result =~ "<a "
    end

    test "handles multiple mentions" do
      result = ChatLive.highlight_mentions("@alice and @bob") |> Phoenix.HTML.safe_to_string()

      assert result =~ "@alice"
      assert result =~ "@bob"
      # Both should be wrapped
      assert length(String.split(result, "text-flint-ember")) == 3
    end

    test "preserves non-mention text" do
      result = ChatLive.highlight_mentions("hello world") |> Phoenix.HTML.safe_to_string()

      assert result == "hello world"
    end

    test "returns empty string for empty content" do
      result = ChatLive.highlight_mentions("")
      assert Phoenix.HTML.safe_to_string(result) == ""
    end

    test "content with only whitespace" do
      result = ChatLive.highlight_mentions("   ")
      assert Phoenix.HTML.safe_to_string(result) == "   "
    end
  end

  describe "highlight_mentions/2 with members (matched)" do
    setup do
      members = [
        %{
          user: %{id: 42, username: "alice", email: "alice@test.com"},
          role: %{color: "#FF0000"}
        },
        %{
          user: %{id: 99, username: "bob", email: "bob@test.com"},
          role: %{color: "#00FF00"}
        },
        %{
          user: %{id: 7, username: "norole", email: "norole@test.com"},
          role: nil
        }
      ]

      %{members: members}
    end

    test "renders matched mention as clickable link", %{members: members} do
      result =
        ChatLive.highlight_mentions("hello @alice", members) |> Phoenix.HTML.safe_to_string()

      assert result =~ "<a href=\"/profile/42\""
      assert result =~ "@alice"
    end

    test "uses role color for matched mention", %{members: members} do
      result =
        ChatLive.highlight_mentions("hello @alice", members) |> Phoenix.HTML.safe_to_string()

      assert result =~ "color: #FF0000"
      assert result =~ "#FF000033"
    end

    test "falls back to ember for unmatched mention", %{members: members} do
      result =
        ChatLive.highlight_mentions("hello @unknown", members) |> Phoenix.HTML.safe_to_string()

      assert result =~ "text-flint-ember"
      assert result =~ "<span"
      refute result =~ "<a "
    end

    test "matches mentions case-insensitively", %{members: members} do
      result =
        ChatLive.highlight_mentions("hello @Alice", members) |> Phoenix.HTML.safe_to_string()

      assert result =~ "<a href=\"/profile/42\""
    end

    test "uses default color when member has no role", %{members: members} do
      result =
        ChatLive.highlight_mentions("hello @norole", members) |> Phoenix.HTML.safe_to_string()

      assert result =~ "<a href=\"/profile/7\""
      # Falls back to #F5EDE6 (flint-text warm white)
      assert result =~ "#F5EDE6"
    end

    test "handles mix of matched and unmatched", %{members: members} do
      result =
        ChatLive.highlight_mentions("@alice and @stranger", members)
        |> Phoenix.HTML.safe_to_string()

      # alice is a link
      assert result =~ "<a href=\"/profile/42\""
      # stranger is a span
      assert result =~ "text-flint-ember"
    end

    test "highlights multiple different members", %{members: members} do
      result =
        ChatLive.highlight_mentions("@alice and @bob", members)
        |> Phoenix.HTML.safe_to_string()

      assert result =~ "<a href=\"/profile/42\""
      assert result =~ "<a href=\"/profile/99\""
      assert result =~ "#FF0000"
      assert result =~ "#00FF00"
    end
  end

  describe "highlight_mentions/2 edge cases" do
    test "mention at start of string" do
      result = ChatLive.highlight_mentions("@alice hello") |> Phoenix.HTML.safe_to_string()
      assert result =~ "@alice"
      assert result =~ "text-flint-ember"
    end

    test "mention at end of string" do
      result = ChatLive.highlight_mentions("hello @alice") |> Phoenix.HTML.safe_to_string()
      assert result =~ "@alice"
      assert result =~ "text-flint-ember"
    end

    test "multiple mentions of same user" do
      result =
        ChatLive.highlight_mentions("@alice said @alice") |> Phoenix.HTML.safe_to_string()

      # Should have 2 spans
      assert length(String.split(result, "text-flint-ember")) == 3
    end

    test "mention adjacent to punctuation" do
      result = ChatLive.highlight_mentions("(@alice)") |> Phoenix.HTML.safe_to_string()
      assert result =~ "@alice"
    end

    test "mention regex only matches word characters" do
      result = ChatLive.highlight_mentions("@<script>alert(1)</script>")
      html = Phoenix.HTML.safe_to_string(result)
      # @(\w+) won't match @<script> because < is not a word char
      refute html =~ "text-flint-ember"
    end
  end
end
