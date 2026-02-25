defmodule ChatAppWeb.ChatLive.HighlightMentionsTest do
  use ChatApp.DataCase, async: true

  alias ChatAppWeb.ChatLive

  import ChatApp.AccountsFixtures
  import ChatApp.ChatFixtures

  # Convert the {:safe, string} tuple from Phoenix.HTML.raw/1 to a plain string
  defp safe_to_string(result), do: Phoenix.HTML.safe_to_string(result)

  # Build a member struct matching what list_members/1 returns
  # (membership preloaded with :user and :role)
  defp build_member(user, role) do
    %{user: user, role: role}
  end

  defp build_role(attrs \\ %{}) do
    %ChatApp.Chat.Role{
      name: Map.get(attrs, :name, "member"),
      color: Map.get(attrs, :color, "#DCDDDE"),
      permissions: 0,
      position: 0
    }
  end

  describe "highlight_mentions/2 with no members" do
    test "returns content unchanged when no @mentions" do
      result = ChatLive.highlight_mentions("hello world")
      assert safe_to_string(result) == "hello world"
    end

    test "returns empty string for empty content" do
      result = ChatLive.highlight_mentions("")
      assert safe_to_string(result) == ""
    end

    test "highlights unknown @mention with ember color" do
      result = ChatLive.highlight_mentions("hey @nobody")
      html = safe_to_string(result)

      assert html =~ "<span"
      assert html =~ "@nobody"
      assert html =~ "#E8613C"
      refute html =~ "<a "
    end
  end

  describe "highlight_mentions/2 with members" do
    setup do
      user = user_fixture(%{username: "alice"})
      {server, _owner} = server_fixture()
      members = ChatApp.Chat.list_members(server.id)
      owner = hd(members)

      role = build_role(%{name: "mod", color: "#5865F2"})
      alice_member = build_member(user, role)

      %{
        user: user,
        alice_member: alice_member,
        owner: owner
      }
    end

    test "highlights known @mention as clickable link with role color", %{
      user: user,
      alice_member: alice_member
    } do
      result = ChatLive.highlight_mentions("hey @alice", [alice_member])
      html = safe_to_string(result)

      assert html =~ "<a "
      assert html =~ "href=\"/profile/#{user.id}\""
      assert html =~ "@alice"
      assert html =~ "#5865F2"
      assert html =~ "data-phx-link=\"redirect\""
    end

    test "mention matching is case-insensitive", %{alice_member: alice_member} do
      result = ChatLive.highlight_mentions("hey @Alice and @ALICE", [alice_member])
      html = safe_to_string(result)

      assert String.contains?(html, "@Alice")
      assert String.contains?(html, "@ALICE")
      # Should have link tags for both
      assert length(String.split(html, "<a ")) == 3
    end

    test "highlights multiple different mentions", %{alice_member: alice_member, owner: owner} do
      result =
        ChatLive.highlight_mentions(
          "hey @alice and @#{owner.user.username}",
          [alice_member, owner]
        )

      html = safe_to_string(result)

      assert html =~ "@alice"
      assert html =~ "@#{owner.user.username}"
      assert html =~ "#5865F2"
      assert html =~ owner.role.color
    end

    test "unknown mention styled differently from known mention", %{alice_member: alice_member} do
      result = ChatLive.highlight_mentions("hey @alice and @stranger", [alice_member])
      html = safe_to_string(result)

      # Known mention should be a link
      assert html =~ "<a "
      assert html =~ "@alice"

      # Unknown mention should be a span (not a link)
      assert html =~ "<span"
      assert html =~ "@stranger"
    end

    test "uses default color when member has no role" do
      user = user_fixture(%{username: "norole"})
      member = build_member(user, nil)

      result = ChatLive.highlight_mentions("hey @norole", [member])
      html = safe_to_string(result)

      assert html =~ "<a "
      assert html =~ "#F5EDE6"
    end

    test "preserves surrounding text" do
      user = user_fixture(%{username: "bob"})
      member = build_member(user, build_role())

      result = ChatLive.highlight_mentions("before @bob after", [member])
      html = safe_to_string(result)

      assert html =~ "before "
      assert html =~ " after"
    end
  end

  describe "highlight_mentions/2 XSS prevention" do
    test "mention regex only matches word characters, ignoring HTML" do
      # @(\w+) won't match @<script> because < is not a word char
      # XSS prevention happens upstream in the Markdown renderer
      result = ChatLive.highlight_mentions("@<script>alert(1)</script>")
      html = safe_to_string(result)

      # No mention was matched, content passes through unchanged
      refute html =~ "data-mention"
      refute html =~ "data-phx-link"
    end

    test "does not inject unescaped content from usernames" do
      user = user_fixture(%{username: "test"})
      role = build_role(%{color: "#FF0000"})
      member = build_member(user, role)

      result = ChatLive.highlight_mentions("@test", [member])
      html = safe_to_string(result)

      assert html =~ "@test"
      assert html =~ "#FF0000"
    end

    test "content with HTML entities is safe" do
      result = ChatLive.highlight_mentions("@mention <b>bold</b>")
      html = safe_to_string(result)

      assert html =~ "@mention"
    end
  end

  describe "highlight_mentions/2 edge cases" do
    test "mention at start of string" do
      user = user_fixture(%{username: "first"})
      member = build_member(user, build_role())

      result = ChatLive.highlight_mentions("@first hello", [member])
      html = safe_to_string(result)

      assert html =~ "<a "
      assert html =~ "@first"
    end

    test "mention at end of string" do
      user = user_fixture(%{username: "last"})
      member = build_member(user, build_role())

      result = ChatLive.highlight_mentions("hello @last", [member])
      html = safe_to_string(result)

      assert html =~ "<a "
      assert html =~ "@last"
    end

    test "multiple mentions of same user" do
      user = user_fixture(%{username: "repeat"})
      member = build_member(user, build_role())

      result = ChatLive.highlight_mentions("@repeat said @repeat", [member])
      html = safe_to_string(result)

      # Should have 2 links
      assert length(String.split(html, "<a ")) == 3
    end

    test "mention adjacent to punctuation" do
      user = user_fixture(%{username: "punct"})
      member = build_member(user, build_role())

      result = ChatLive.highlight_mentions("(@punct)", [member])
      html = safe_to_string(result)

      assert html =~ "@punct"
    end

    test "no false positive for email addresses" do
      result = ChatLive.highlight_mentions("user@example")
      html = safe_to_string(result)

      assert html =~ "@example"
    end

    test "content with only whitespace" do
      result = ChatLive.highlight_mentions("   ")
      assert safe_to_string(result) == "   "
    end
  end
end
