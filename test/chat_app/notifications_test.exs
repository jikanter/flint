defmodule ChatApp.NotificationsTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Notifications
  alias ChatApp.Notifications.DeviceToken
  import ChatApp.AccountsFixtures
  import ChatApp.NotificationsFixtures

  describe "register_device/4" do
    test "registers a new device token for a user" do
      user = user_fixture()
      token = unique_device_token()

      assert {:ok, %DeviceToken{} = dt} =
               Notifications.register_device(user.id, token, "apns")

      assert dt.user_id == user.id
      assert dt.token == token
      assert dt.platform == "apns"
      assert dt.last_seen_at
    end

    test "registers a device token with device_id" do
      user = user_fixture()
      token = unique_device_token()
      device_id = unique_device_id()

      assert {:ok, %DeviceToken{} = dt} =
               Notifications.register_device(user.id, token, "fcm", device_id)

      assert dt.device_id == device_id
      assert dt.platform == "fcm"
    end

    test "upserts when the same token is registered again" do
      user = user_fixture()
      token = unique_device_token()

      assert {:ok, %DeviceToken{id: id1}} =
               Notifications.register_device(user.id, token, "apns")

      # Registering the same token again should upsert
      assert {:ok, %DeviceToken{}} =
               Notifications.register_device(user.id, token, "apns")

      # Should still be only one token in the database
      tokens = Notifications.list_device_tokens(user.id)
      assert length(tokens) == 1
      assert hd(tokens).id == id1
    end

    test "allows multiple tokens for the same user" do
      user = user_fixture()
      token1 = unique_device_token()
      token2 = unique_device_token()

      assert {:ok, _} = Notifications.register_device(user.id, token1, "apns")
      assert {:ok, _} = Notifications.register_device(user.id, token2, "fcm")

      tokens = Notifications.list_device_tokens(user.id)
      assert length(tokens) == 2
    end

    test "rejects invalid platform" do
      user = user_fixture()
      token = unique_device_token()

      assert {:error, changeset} =
               Notifications.register_device(user.id, token, "invalid_platform")

      assert %{platform: ["is invalid"]} = errors_on(changeset)
    end
  end

  describe "unregister_device/1" do
    test "removes a device token" do
      user = user_fixture()
      dt = device_token_fixture(user)

      assert {:ok, 1} = Notifications.unregister_device(dt.token)
      assert [] = Notifications.list_device_tokens(user.id)
    end

    test "returns 0 when token does not exist" do
      assert {:ok, 0} = Notifications.unregister_device("nonexistent_token")
    end

    test "only removes the specified token" do
      user = user_fixture()
      dt1 = device_token_fixture(user)
      _dt2 = device_token_fixture(user)

      assert {:ok, 1} = Notifications.unregister_device(dt1.token)
      assert length(Notifications.list_device_tokens(user.id)) == 1
    end
  end

  describe "list_device_tokens/1" do
    test "returns all tokens for a user" do
      user = user_fixture()
      _dt1 = device_token_fixture(user, %{platform: "apns"})
      _dt2 = device_token_fixture(user, %{platform: "fcm"})

      tokens = Notifications.list_device_tokens(user.id)
      assert length(tokens) == 2

      platforms = Enum.map(tokens, & &1.platform) |> Enum.sort()
      assert platforms == ["apns", "fcm"]
    end

    test "returns empty list for user with no tokens" do
      user = user_fixture()
      assert [] = Notifications.list_device_tokens(user.id)
    end

    test "does not return tokens from other users" do
      user1 = user_fixture()
      user2 = user_fixture()
      _dt = device_token_fixture(user1)

      assert [] = Notifications.list_device_tokens(user2.id)
    end
  end

  describe "send_push/2" do
    test "returns ok with count of tokens" do
      user = user_fixture()
      _dt1 = device_token_fixture(user, %{platform: "apns"})
      _dt2 = device_token_fixture(user, %{platform: "fcm"})

      notification = %{title: "Test", body: "Hello"}
      assert {:ok, 2} = Notifications.send_push(user.id, notification)
    end

    test "returns 0 when user has no tokens" do
      user = user_fixture()

      notification = %{title: "Test", body: "Hello"}
      assert {:ok, 0} = Notifications.send_push(user.id, notification)
    end
  end

  describe "list_device_tokens_for_users/1" do
    test "returns tokens for multiple users" do
      user1 = user_fixture()
      user2 = user_fixture()
      _dt1 = device_token_fixture(user1, %{platform: "apns"})
      _dt2 = device_token_fixture(user2, %{platform: "fcm"})

      tokens = Notifications.list_device_tokens_for_users([user1.id, user2.id])
      assert length(tokens) == 2
    end

    test "returns empty list for empty user ids" do
      assert [] = Notifications.list_device_tokens_for_users([])
    end
  end

  describe "notify_channel_message/3" do
    import ChatApp.ChatFixtures

    test "returns :push_disabled when push is not enabled" do
      sender = user_fixture()
      {server, _owner} = server_fixture(sender)
      channel = channel_fixture(server)
      message = message_fixture(channel, sender) |> ChatApp.Repo.preload(:user)

      # Push is disabled in test env
      assert {:ok, :push_disabled} =
               Notifications.notify_channel_message(message, channel, sender.id)
    end

    test "accepts valid arguments for channel message notification" do
      sender = user_fixture()
      recipient = user_fixture()
      {server, _owner} = server_fixture(sender)

      ChatApp.Chat.create_membership(server, recipient)
      _dt = device_token_fixture(recipient, %{platform: "apns"})

      channel = channel_fixture(server)
      message = message_fixture(channel, sender) |> ChatApp.Repo.preload(:user)

      # Should not raise — push is disabled, returns immediately
      assert {:ok, :push_disabled} =
               Notifications.notify_channel_message(message, channel, sender.id)
    end
  end

  describe "notify_dm_message/3" do
    test "returns :push_disabled when push is not enabled" do
      sender = user_fixture()
      recipient = user_fixture()

      {:ok, conversation} = ChatApp.DirectMessages.find_or_create_dm(sender.id, recipient.id)

      {:ok, message} =
        ChatApp.DirectMessages.create_message(
          %{"content" => "Hello!"},
          conversation,
          sender
        )

      message = ChatApp.Repo.preload(message, :user)

      assert {:ok, :push_disabled} =
               Notifications.notify_dm_message(message, conversation, sender.id)
    end

    test "accepts valid arguments for DM notification" do
      sender = user_fixture()
      recipient = user_fixture()

      {:ok, conversation} = ChatApp.DirectMessages.find_or_create_dm(sender.id, recipient.id)
      _dt = device_token_fixture(recipient, %{platform: "fcm"})

      {:ok, message} =
        ChatApp.DirectMessages.create_message(
          %{"content" => "Test"},
          conversation,
          sender
        )

      message = ChatApp.Repo.preload(message, :user)

      assert {:ok, :push_disabled} =
               Notifications.notify_dm_message(message, conversation, sender.id)
    end
  end

  describe "cleanup_stale_tokens/0" do
    test "removes tokens not seen in 90 days" do
      user = user_fixture()
      dt = device_token_fixture(user)

      # Manually backdate the last_seen_at to 91 days ago
      stale_date = DateTime.add(DateTime.utc_now(), -91, :day)

      Repo.update_all(
        from(d in DeviceToken, where: d.id == ^dt.id),
        set: [last_seen_at: stale_date]
      )

      assert {:ok, 1} = Notifications.cleanup_stale_tokens()
      assert [] = Notifications.list_device_tokens(user.id)
    end

    test "keeps recent tokens" do
      user = user_fixture()
      _dt = device_token_fixture(user)

      assert {:ok, 0} = Notifications.cleanup_stale_tokens()
      assert length(Notifications.list_device_tokens(user.id)) == 1
    end
  end
end
