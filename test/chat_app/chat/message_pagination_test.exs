defmodule ChatApp.Chat.MessagePaginationTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Chat

  import ChatApp.ChatFixtures

  setup do
    {server, user} = server_fixture()
    channels = Chat.list_channels(server.id)
    channel = hd(channels)
    %{channel: channel, user: user}
  end

  describe "list_messages/2 pagination" do
    test "returns messages in ascending order", %{channel: channel, user: user} do
      m1 = message_fixture(channel, user, %{"content" => "first"})
      m2 = message_fixture(channel, user, %{"content" => "second"})
      m3 = message_fixture(channel, user, %{"content" => "third"})

      messages = Chat.list_messages(channel.id)
      ids = Enum.map(messages, & &1.id)

      assert ids == [m1.id, m2.id, m3.id]
    end

    test "respects limit option", %{channel: channel, user: user} do
      for i <- 1..10 do
        message_fixture(channel, user, %{"content" => "msg #{i}"})
      end

      messages = Chat.list_messages(channel.id, limit: 3)
      assert length(messages) == 3
    end

    test "default limit is 50", %{channel: channel, user: user} do
      for i <- 1..5 do
        message_fixture(channel, user, %{"content" => "msg #{i}"})
      end

      messages = Chat.list_messages(channel.id)
      assert length(messages) == 5
    end

    test "before_id returns messages with id less than cursor", %{channel: channel, user: user} do
      m1 = message_fixture(channel, user, %{"content" => "first"})
      m2 = message_fixture(channel, user, %{"content" => "second"})
      m3 = message_fixture(channel, user, %{"content" => "third"})

      messages = Chat.list_messages(channel.id, before_id: m3.id)
      ids = Enum.map(messages, & &1.id)

      assert m1.id in ids
      assert m2.id in ids
      refute m3.id in ids
    end

    test "before_id with limit paginates correctly", %{channel: channel, user: user} do
      msgs =
        for i <- 1..10 do
          message_fixture(channel, user, %{"content" => "msg #{i}"})
        end

      last = List.last(msgs)

      page = Chat.list_messages(channel.id, before_id: last.id, limit: 3)
      assert length(page) == 3

      # Should be the 3 messages immediately before the last one
      page_ids = Enum.map(page, & &1.id)
      expected_ids = msgs |> Enum.slice(6, 3) |> Enum.map(& &1.id)
      assert page_ids == expected_ids
    end

    test "returns empty list for channel with no messages", %{channel: _channel, user: user} do
      {server2, _} = server_fixture(user)
      channel2 = channel_fixture(server2)

      assert Chat.list_messages(channel2.id) == []
    end

    test "does not return messages from other channels", %{channel: channel, user: user} do
      {server2, user2} = server_fixture()
      channel2 = channel_fixture(server2)

      message_fixture(channel, user, %{"content" => "in channel 1"})
      message_fixture(channel2, user2, %{"content" => "in channel 2"})

      messages = Chat.list_messages(channel.id)
      assert length(messages) == 1
      assert hd(messages).content == "in channel 1"
    end

    test "messages include preloaded associations", %{channel: channel, user: user} do
      message_fixture(channel, user, %{"content" => "with preloads"})

      [msg] = Chat.list_messages(channel.id)
      assert %ChatApp.Accounts.User{} = msg.user
      assert is_list(msg.reactions)
      assert is_list(msg.link_previews)
    end
  end
end
