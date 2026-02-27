defmodule ChatApp.Chat.Wave3Test do
  use ChatApp.DataCase, async: true

  alias ChatApp.{Chat, Accounts}

  setup do
    {:ok, user} =
      Accounts.register_user(%{
        email: "wave3@example.com",
        username: "wave3user",
        password: "validpassword123"
      })

    {:ok, server} = Chat.create_server(%{name: "Wave3 Server"}, user)
    channel = hd(Chat.list_channels(server.id))

    %{server: server, channel: channel, user: user}
  end

  describe "notification settings" do
    test "defaults to all", %{user: user, channel: channel} do
      assert Chat.get_notification_level(user.id, channel.id) == "all"
    end

    test "can set to mentions", %{user: user, channel: channel} do
      {:ok, _} = Chat.set_notification_level(user.id, channel.id, "mentions")
      assert Chat.get_notification_level(user.id, channel.id) == "mentions"
    end

    test "can set to none (muted)", %{user: user, channel: channel} do
      {:ok, _} = Chat.set_notification_level(user.id, channel.id, "none")
      assert Chat.get_notification_level(user.id, channel.id) == "none"
    end

    test "can update existing setting", %{user: user, channel: channel} do
      {:ok, _} = Chat.set_notification_level(user.id, channel.id, "mentions")
      {:ok, _} = Chat.set_notification_level(user.id, channel.id, "all")
      assert Chat.get_notification_level(user.id, channel.id) == "all"
    end

    test "loads levels for server", %{user: user, server: server, channel: channel} do
      {:ok, _} = Chat.set_notification_level(user.id, channel.id, "none")
      levels = Chat.notification_levels_for_server(user.id, server.id)
      assert Map.get(levels, channel.id) == "none"
    end
  end

  describe "thread read tracking" do
    test "marks thread as read", %{user: user, channel: channel} do
      {:ok, parent} = Chat.create_message(%{content: "parent message"}, channel, user)
      {:ok, _} = Chat.mark_thread_read(user.id, parent.id)
      # No error means success
    end

    test "updates existing thread read", %{user: user, channel: channel} do
      {:ok, parent} = Chat.create_message(%{content: "parent message"}, channel, user)
      {:ok, _} = Chat.mark_thread_read(user.id, parent.id)
      {:ok, _} = Chat.mark_thread_read(user.id, parent.id)
      # Should update without error
    end
  end

  describe "slow mode" do
    test "slowmode_remaining returns 0 when disabled", %{channel: channel, user: user} do
      assert Chat.slowmode_remaining(channel, user.id) == 0
    end

    test "slowmode_remaining returns 0 when no messages sent", %{channel: channel, user: user} do
      {:ok, channel} = Chat.update_channel(channel, %{slowmode_seconds: 60})
      assert Chat.slowmode_remaining(channel, user.id) == 0
    end

    test "slowmode_remaining returns positive when in cooldown", %{channel: channel, user: user} do
      {:ok, channel} = Chat.update_channel(channel, %{slowmode_seconds: 600})
      {:ok, _} = Chat.create_message(%{content: "test"}, channel, user)
      remaining = Chat.slowmode_remaining(channel, user.id)
      assert remaining > 0 && remaining <= 600
    end

    test "channel validates slowmode_seconds options" do
      changeset = Chat.Channel.changeset(%Chat.Channel{}, %{name: "test", slowmode_seconds: 7})
      refute changeset.valid?
    end

    test "channel accepts valid slowmode_seconds" do
      changeset = Chat.Channel.changeset(%Chat.Channel{}, %{name: "test", slowmode_seconds: 30})
      assert changeset.valid?
    end
  end
end
