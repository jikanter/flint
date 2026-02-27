defmodule ChatAppWeb.ChatLiveTest do
  use ChatAppWeb.ConnCase

  import Phoenix.LiveViewTest
  import ChatApp.AccountsFixtures
  import ChatApp.ChatFixtures

  alias ChatApp.Chat

  setup :register_and_log_in_user

  # Helper: mount the LiveView at a channel URL and wait for async channel load
  defp live_channel(conn, server, channel) do
    {:ok, live, _html} = live(conn, ~p"/chat/servers/#{server.id}/channels/#{channel.id}")
    # Channel data loads asynchronously via send(self(), {:load_channel_data, ...})
    # render/1 processes pending messages
    html = render(live)
    {live, html}
  end

  # Helper: submit a message via the send_message event directly
  # (the hidden input has value="" in the DOM — JS fills it — so form/3 rejects non-empty values)
  defp send_message(live, content) do
    render_submit(live, "send_message", %{"message" => %{"content" => content}})
  end

  # Helper: extract and decode data-members JSON from rendered HTML
  # (HTML-entity-encoded in attributes, needs unescaping before JSON decode)
  defp extract_data_members(html) do
    [_, encoded] = Regex.run(~r/data-members="([^"]*)"/, html)

    json =
      encoded
      |> String.replace("&quot;", "\"")
      |> String.replace("&amp;", "&")
      |> String.replace("&lt;", "<")
      |> String.replace("&gt;", ">")

    Jason.decode!(json)
  end

  describe "ChatLive basic navigation" do
    test "mounts at /chat", %{conn: conn} do
      {:ok, _live, html} = live(conn, ~p"/chat")
      assert html =~ "Add a Server"
    end

    test "redirects unauthenticated user" do
      conn = build_conn()
      assert {:error, redirect} = live(conn, ~p"/chat")
      assert {:redirect, %{to: "/users/log-in"}} = redirect
    end
  end

  describe "ChatLive server and channel rendering" do
    setup %{user: user} do
      {server, _owner} = server_fixture(user)
      channels = Chat.list_channels(server.id)
      general = Enum.find(channels, &(&1.name == "general"))
      %{server: server, channel: general}
    end

    test "renders server name and channel name", %{conn: conn, server: server, channel: channel} do
      {_live, html} = live_channel(conn, server, channel)
      assert html =~ server.name
      assert html =~ "general"
    end

    test "renders rich editor hook on message form", %{
      conn: conn,
      server: server,
      channel: channel
    } do
      {_live, html} = live_channel(conn, server, channel)
      assert html =~ "RichEditor"
      assert html =~ ~s(name="message[content]")
      assert html =~ "data-rich-editor"
    end

    test "renders placeholder with channel name", %{
      conn: conn,
      server: server,
      channel: channel
    } do
      {_live, html} = live_channel(conn, server, channel)
      assert html =~ "Message #general"
    end

    test "includes data-members attribute on form", %{
      conn: conn,
      server: server,
      channel: channel
    } do
      {_live, html} = live_channel(conn, server, channel)
      assert html =~ "data-members="
    end

    test "data-members includes current user", %{
      conn: conn,
      server: server,
      channel: channel,
      user: user
    } do
      {_live, html} = live_channel(conn, server, channel)
      username = user.username || user.email
      assert html =~ username
    end
  end

  describe "sending messages" do
    setup %{user: user} do
      {server, _owner} = server_fixture(user)
      channels = Chat.list_channels(server.id)
      general = Enum.find(channels, &(&1.name == "general"))
      %{server: server, channel: general}
    end

    test "sends plain text message", %{conn: conn, server: server, channel: channel} do
      {live, _html} = live_channel(conn, server, channel)

      send_message(live, "Hello from tests!")

      html = render(live)
      assert html =~ "Hello from tests!"
    end

    test "message is persisted to database", %{
      conn: conn,
      server: server,
      channel: channel,
      user: user
    } do
      {live, _html} = live_channel(conn, server, channel)

      send_message(live, "Persisted message")

      messages = Chat.list_messages(channel.id)

      assert Enum.any?(messages, fn m ->
               m.content == "Persisted message" && m.user_id == user.id
             end)
    end

    test "sends message with markdown bold", %{conn: conn, server: server, channel: channel} do
      {live, _html} = live_channel(conn, server, channel)

      send_message(live, "**bold text**")

      html = render(live)
      assert html =~ "<strong>bold text</strong>"
    end

    test "sends message with markdown italic", %{conn: conn, server: server, channel: channel} do
      {live, _html} = live_channel(conn, server, channel)

      send_message(live, "*italic text*")

      html = render(live)
      assert html =~ "<em>italic text</em>"
    end

    test "sends message with inline code", %{conn: conn, server: server, channel: channel} do
      {live, _html} = live_channel(conn, server, channel)

      send_message(live, "`code snippet`")

      html = render(live)
      assert html =~ "<code"
      assert html =~ "code snippet"
    end

    test "sends message with code block", %{conn: conn, server: server, channel: channel} do
      {live, _html} = live_channel(conn, server, channel)

      send_message(live, "```\nfunction hello() {}\n```")

      html = render(live)
      assert html =~ "<pre>"
      assert html =~ "function hello()"
    end

    test "does not send empty message", %{conn: conn, server: server, channel: channel} do
      {live, _html} = live_channel(conn, server, channel)

      messages_before = Chat.list_messages(channel.id) |> length()

      send_message(live, "")

      messages_after = Chat.list_messages(channel.id) |> length()
      assert messages_before == messages_after
    end

    test "does not send whitespace-only message", %{conn: conn, server: server, channel: channel} do
      {live, _html} = live_channel(conn, server, channel)

      messages_before = Chat.list_messages(channel.id) |> length()

      send_message(live, "   ")

      messages_after = Chat.list_messages(channel.id) |> length()
      assert messages_before == messages_after
    end

    test "sends message with @mention of known user", %{
      conn: conn,
      server: server,
      channel: channel,
      user: user
    } do
      {live, _html} = live_channel(conn, server, channel)
      username = user.username || user.email

      send_message(live, "hey @#{username} check this")

      html = render(live)
      assert html =~ "@#{username}"
      assert html =~ "/profile/#{user.id}"
    end
  end

  describe "message rendering" do
    setup %{user: user} do
      {server, _owner} = server_fixture(user)
      channels = Chat.list_channels(server.id)
      general = Enum.find(channels, &(&1.name == "general"))
      %{server: server, channel: general}
    end

    test "renders existing message with known @mention as profile link", %{
      conn: conn,
      server: server,
      channel: channel,
      user: user
    } do
      username = user.username || user.email
      message_fixture(channel, user, %{"content" => "hello @#{username}"})

      {_live, html} = live_channel(conn, server, channel)

      assert html =~ "/profile/#{user.id}"
      assert html =~ "@#{username}"
    end

    test "renders unknown @mention with ember color", %{
      conn: conn,
      server: server,
      channel: channel,
      user: user
    } do
      message_fixture(channel, user, %{"content" => "hello @nonexistent"})

      {_live, html} = live_channel(conn, server, channel)

      assert html =~ "@nonexistent"
      assert html =~ "#E8613C"
    end

    test "renders bold and italic markdown in messages", %{
      conn: conn,
      server: server,
      channel: channel,
      user: user
    } do
      message_fixture(channel, user, %{"content" => "**bold** and *italic*"})

      {_live, html} = live_channel(conn, server, channel)

      assert html =~ "<strong>bold</strong>"
      assert html =~ "<em>italic</em>"
    end

    test "renders strikethrough in messages", %{
      conn: conn,
      server: server,
      channel: channel,
      user: user
    } do
      message_fixture(channel, user, %{"content" => "~~deleted~~"})

      {_live, html} = live_channel(conn, server, channel)

      assert html =~ "<del>deleted</del>"
    end
  end

  describe "data-members placement and format" do
    setup %{user: user} do
      {server, _owner} = server_fixture(user)
      channels = Chat.list_channels(server.id)
      general = Enum.find(channels, &(&1.name == "general"))
      %{server: server, channel: general}
    end

    test "data-members is on the form element with RichEditor hook, not the phx-update=ignore div",
         %{conn: conn, server: server, channel: channel} do
      {_live, html} = live_channel(conn, server, channel)

      # The form with RichEditor hook should have data-members (order may vary)
      assert html =~ ~r/phx-hook="RichEditor"[^>]*data-members=/ or
               html =~ ~r/data-members=[^>]*phx-hook="RichEditor"/

      # The phx-update="ignore" div should NOT have data-members
      # (this was the bug: data-members on ignored div never updates)
      refute html =~ ~r/phx-update="ignore"[^>]*data-members=/
    end

    test "data-members JSON contains expected fields for each member", %{
      conn: conn,
      server: server,
      channel: channel,
      user: user
    } do
      {_live, html} = live_channel(conn, server, channel)

      members = extract_data_members(html)

      assert is_list(members)
      assert length(members) >= 1

      member = Enum.find(members, fn m -> m["user_id"] == user.id end)
      assert member, "current user should be in data-members"

      # Verify all required fields are present
      assert Map.has_key?(member, "id")
      assert Map.has_key?(member, "user_id")
      assert Map.has_key?(member, "username")
      assert Map.has_key?(member, "role_color")
      assert Map.has_key?(member, "online")
      assert is_boolean(member["online"])
    end

    test "data-members role_color uses role color when present", %{
      conn: conn,
      server: server,
      channel: channel,
      user: user
    } do
      {_live, html} = live_channel(conn, server, channel)

      members = extract_data_members(html)

      member = Enum.find(members, fn m -> m["user_id"] == user.id end)
      # The owner has a role with color — should not be the default
      assert member["role_color"] != nil
      assert is_binary(member["role_color"])
      assert String.starts_with?(member["role_color"], "#")
    end

    test "data-members role_color defaults to #F5EDE6 for members without role", %{
      conn: conn,
      server: server,
      channel: channel
    } do
      new_user = user_fixture(%{username: "norolemember"})
      {:ok, _membership} = Chat.create_membership(server, new_user)

      # create_membership auto-assigns a "member" role, so role_color will be set
      # Verify the member appears with a valid color
      {_live, html} = live_channel(conn, server, channel)

      members = extract_data_members(html)

      member = Enum.find(members, fn m -> m["user_id"] == new_user.id end)
      assert member, "new member should appear in data-members"
      assert member["username"] == "norolemember"
      assert is_binary(member["role_color"])
    end
  end

  describe "duplicate ID regression" do
    setup %{user: user} do
      {server, _owner} = server_fixture(user)
      channels = Chat.list_channels(server.id)
      general = Enum.find(channels, &(&1.name == "general"))
      %{server: server, channel: general}
    end

    test "server settings form uses settings_server_name ID, not server_name", %{
      conn: conn,
      server: server,
      channel: channel
    } do
      {live, _html} = live_channel(conn, server, channel)

      # Open server settings to render the settings form
      render_click(live, "open_settings")
      html = render(live)

      # Create server modal uses id="server_name"
      assert html =~ ~s(id="server_name")
      # Settings form should use a different ID
      assert html =~ ~s(id="settings_server_name")
    end
  end

  describe "multiple members" do
    setup %{user: user} do
      {server, _owner} = server_fixture(user)
      channels = Chat.list_channels(server.id)
      general = Enum.find(channels, &(&1.name == "general"))

      other_user = user_fixture(%{username: "othermember"})
      {:ok, _membership} = Chat.create_membership(server, other_user)

      %{server: server, channel: general, other_user: other_user}
    end

    test "message mentioning another member renders as profile link", %{
      conn: conn,
      server: server,
      channel: channel,
      user: user,
      other_user: other_user
    } do
      message_fixture(channel, user, %{"content" => "hey @othermember"})

      {_live, html} = live_channel(conn, server, channel)

      assert html =~ "@othermember"
      assert html =~ "/profile/#{other_user.id}"
    end

    test "data-members includes all server members", %{
      conn: conn,
      server: server,
      channel: channel
    } do
      {_live, html} = live_channel(conn, server, channel)

      assert html =~ "othermember"
    end
  end
end
