defmodule ChatAppWeb.ChatLiveSendMessageTest do
  @moduledoc """
  Regression test for bug #6: message input not clearing after send.

  The fix uses push_event("message_sent", %{}) after successful message creation.
  This test verifies the server-side behavior: after sending a message, the
  message_sent push event is dispatched to the client (matched by RichEditor hook).
  """
  use ChatAppWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import ChatApp.ChatFixtures

  setup :register_and_log_in_user

  setup %{user: user} do
    {server, _user} = server_fixture(user)
    channels = ChatApp.Chat.list_channels(server.id)
    channel = hd(channels)
    %{server: server, channel: channel}
  end

  describe "send_message clears input" do
    test "creates message and pushes message_sent event", %{
      conn: conn,
      server: server,
      channel: channel
    } do
      {:ok, view, _html} =
        live(conn, ~p"/chat/servers/#{server.id}/channels/#{channel.id}", on_error: :warn)

      # Submit the send_message event directly (hidden input can't be set via form helper)
      render_submit(view, "send_message", %{message: %{content: "hello world"}})

      # Verify the message was created
      messages = ChatApp.Chat.list_messages(channel.id)
      assert Enum.any?(messages, fn m -> m.content == "hello world" end)

      # Verify the message_sent push_event was sent to the client
      assert_push_event(view, "message_sent", %{})
    end
  end
end
