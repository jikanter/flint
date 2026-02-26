defmodule ChatApp.Moderation.PurgeTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.{Moderation, Chat, Accounts}

  setup do
    {:ok, user} = Accounts.register_user(%{email: "purge@test.com", username: "purge_user"})
    {:ok, server} = Chat.create_server(%{"name" => "Test Server"}, user)
    channel = Chat.list_channels(server.id) |> hd()
    %{user: user, server: server, channel: channel}
  end

  describe "purge_messages/2" do
    test "deletes specified number of recent messages", %{
      channel: channel,
      user: user
    } do
      for i <- 1..5 do
        Chat.create_message(%{"content" => "msg #{i}"}, channel, user)
      end

      assert {:ok, 3} = Moderation.purge_messages(channel.id, count: 3)
      remaining = Chat.list_messages(channel.id)
      assert length(remaining) == 2
    end

    test "filters by user_id", %{channel: channel, user: user} do
      {:ok, other} =
        Accounts.register_user(%{email: "other@test.com", username: "other_purge"})

      Chat.create_message(%{"content" => "msg from user"}, channel, user)
      Chat.create_message(%{"content" => "msg from other"}, channel, other)
      Chat.create_message(%{"content" => "msg from user 2"}, channel, user)

      assert {:ok, 2} = Moderation.purge_messages(channel.id, count: 10, user_id: user.id)
      remaining = Chat.list_messages(channel.id)
      assert length(remaining) == 1
      assert hd(remaining).user_id == other.id
    end

    test "returns 0 when no messages to purge", %{channel: channel} do
      assert {:ok, 0} = Moderation.purge_messages(channel.id, count: 10)
    end
  end
end
