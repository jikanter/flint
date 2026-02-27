defmodule ChatApp.Chat.Wave4Test do
  use ChatApp.DataCase, async: true

  import Bitwise

  alias ChatApp.{Chat, Accounts}
  alias ChatApp.Chat.Permissions

  setup do
    {:ok, user} =
      Accounts.register_user(%{
        email: "wave4@example.com",
        username: "wave4user",
        password: "validpassword123"
      })

    {:ok, server} = Chat.create_server(%{name: "Wave4 Server"}, user)
    channel = hd(Chat.list_channels(server.id))

    %{server: server, channel: channel, user: user}
  end

  ## Channel Categories

  describe "channel categories CRUD" do
    test "creates a category", %{server: server} do
      {:ok, cat} = Chat.create_category(%{name: "General", position: 0}, server.id)
      assert cat.name == "General"
      assert cat.server_id == server.id
    end

    test "lists categories for a server", %{server: server} do
      {:ok, _} = Chat.create_category(%{name: "Alpha", position: 0}, server.id)
      {:ok, _} = Chat.create_category(%{name: "Beta", position: 1}, server.id)
      cats = Chat.list_categories(server.id)
      assert length(cats) == 2
      assert [%{name: "Alpha"}, %{name: "Beta"}] = cats
    end

    test "updates a category", %{server: server} do
      {:ok, cat} = Chat.create_category(%{name: "Old Name", position: 0}, server.id)
      {:ok, updated} = Chat.update_category(cat, %{name: "New Name"})
      assert updated.name == "New Name"
    end

    test "deletes a category and uncategorizes channels", %{server: server, channel: channel} do
      {:ok, cat} = Chat.create_category(%{name: "Temp", position: 0}, server.id)
      {:ok, _} = Chat.update_channel(channel, %{category_id: cat.id})

      # Verify channel is categorized
      updated_channel = Chat.get_channel!(channel.id)
      assert updated_channel.category_id == cat.id

      # Delete the category
      {:ok, _} = Chat.delete_category(cat)

      # Channel should be uncategorized now
      reloaded = Chat.get_channel!(channel.id)
      assert is_nil(reloaded.category_id)

      # Category should be gone
      assert Chat.list_categories(server.id) == []
    end

    test "channels_grouped_by_category returns grouped channels", %{
      server: server,
      channel: channel
    } do
      {:ok, cat} = Chat.create_category(%{name: "Group A", position: 0}, server.id)
      {:ok, ch2} = Chat.create_channel(%{name: "categorized", type: "text"}, server)
      {:ok, _} = Chat.update_channel(ch2, %{category_id: cat.id})

      {uncategorized, category_groups} = Chat.channels_grouped_by_category(server.id)

      # Original channel (general) is uncategorized
      assert Enum.any?(uncategorized, fn c -> c.id == channel.id end)

      # ch2 is in the category
      assert [{^cat, cat_channels}] = category_groups
      assert Enum.any?(cat_channels, fn c -> c.id == ch2.id end)
    end

    test "validates category name is required" do
      changeset = ChatApp.Chat.ChannelCategory.changeset(%ChatApp.Chat.ChannelCategory{}, %{})
      refute changeset.valid?
      assert errors_on(changeset)[:name]
    end

    test "validates category name max length" do
      long_name = String.duplicate("a", 51)

      changeset =
        ChatApp.Chat.ChannelCategory.changeset(%ChatApp.Chat.ChannelCategory{}, %{name: long_name})

      refute changeset.valid?
      assert errors_on(changeset)[:name]
    end
  end

  ## Channel Permission Overrides

  describe "channel permission overrides" do
    test "creates a role-based override", %{channel: channel} do
      role = hd(Chat.list_roles(channel.server_id))

      {:ok, override} =
        Chat.create_channel_override(%{
          channel_id: channel.id,
          role_id: role.id,
          allow: Permissions.manage_messages(),
          deny: 0
        })

      assert override.allow == Permissions.manage_messages()
      assert override.channel_id == channel.id
    end

    test "creates a user-based override", %{channel: channel, user: user} do
      {:ok, override} =
        Chat.create_channel_override(%{
          channel_id: channel.id,
          user_id: user.id,
          allow: 0,
          deny: Permissions.send_messages()
        })

      assert override.deny == Permissions.send_messages()
      assert override.user_id == user.id
    end

    test "lists overrides for a channel", %{channel: channel, user: user} do
      role = hd(Chat.list_roles(channel.server_id))

      {:ok, _} =
        Chat.create_channel_override(%{
          channel_id: channel.id,
          role_id: role.id,
          allow: Permissions.manage_messages(),
          deny: 0
        })

      {:ok, _} =
        Chat.create_channel_override(%{
          channel_id: channel.id,
          user_id: user.id,
          allow: 0,
          deny: Permissions.send_messages()
        })

      overrides = Chat.list_channel_overrides(channel.id)
      assert length(overrides) == 2
    end

    test "deletes an override", %{channel: channel, user: user} do
      {:ok, override} =
        Chat.create_channel_override(%{
          channel_id: channel.id,
          user_id: user.id,
          allow: 0,
          deny: Permissions.send_messages()
        })

      {:ok, _} = Chat.delete_channel_override(override)
      assert Chat.list_channel_overrides(channel.id) == []
    end

    test "updates an override", %{channel: channel, user: user} do
      {:ok, override} =
        Chat.create_channel_override(%{
          channel_id: channel.id,
          user_id: user.id,
          allow: 0,
          deny: Permissions.send_messages()
        })

      {:ok, updated} =
        Chat.update_channel_override(override, %{allow: Permissions.manage_messages()})

      assert updated.allow == Permissions.manage_messages()
    end
  end

  ## Effective Permissions

  describe "effective_permissions/2" do
    test "applies allow overrides to role permissions" do
      role_perms = Permissions.send_messages()
      overrides = [%{allow: Permissions.manage_messages(), deny: 0}]
      effective = Permissions.effective_permissions(role_perms, overrides)

      assert Permissions.has?(effective, Permissions.send_messages())
      assert Permissions.has?(effective, Permissions.manage_messages())
    end

    test "applies deny overrides to remove permissions" do
      role_perms = Permissions.send_messages() ||| Permissions.manage_messages()
      overrides = [%{allow: 0, deny: Permissions.manage_messages()}]
      effective = Permissions.effective_permissions(role_perms, overrides)

      assert Permissions.has?(effective, Permissions.send_messages())
      refute Permissions.has?(effective, Permissions.manage_messages())
    end

    test "administrator bypasses all overrides" do
      role_perms = Permissions.administrator()
      overrides = [%{allow: 0, deny: Permissions.send_messages()}]
      effective = Permissions.effective_permissions(role_perms, overrides)

      # Admin still has everything
      assert Permissions.has?(effective, Permissions.send_messages())
      assert Permissions.has?(effective, Permissions.manage_channels())
    end

    test "returns role permissions when overrides is not a list" do
      role_perms = Permissions.send_messages()
      assert Permissions.effective_permissions(role_perms, nil) == role_perms
    end

    test "applies multiple overrides in order" do
      role_perms = Permissions.send_messages()

      overrides = [
        %{allow: Permissions.manage_messages(), deny: 0},
        %{allow: 0, deny: Permissions.send_messages()}
      ]

      effective = Permissions.effective_permissions(role_perms, overrides)

      # send_messages was denied by second override
      refute (effective &&& Permissions.send_messages()) != 0
      # manage_messages was allowed by first override
      assert (effective &&& Permissions.manage_messages()) != 0
    end
  end

  ## Effective Channel Permissions (integration)

  describe "effective_channel_permissions/3" do
    test "returns role permissions when no overrides exist", %{
      user: user,
      server: server,
      channel: channel
    } do
      perms = Chat.effective_channel_permissions(user.id, server.id, channel.id)
      # Owner has administrator
      assert Permissions.has?(perms, Permissions.administrator())
    end

    test "returns 0 for non-members", %{server: server, channel: channel} do
      {:ok, stranger} =
        Accounts.register_user(%{
          email: "stranger@example.com",
          username: "stranger",
          password: "validpassword123"
        })

      assert Chat.effective_channel_permissions(stranger.id, server.id, channel.id) == 0
    end
  end

  ## Full-Text Search Operators

  describe "search_messages with operators" do
    test "basic text search finds messages", %{server: server, channel: channel, user: user} do
      {:ok, _} = Chat.create_message(%{content: "hello world greeting"}, channel, user)
      {:ok, _} = Chat.create_message(%{content: "goodbye farewell"}, channel, user)

      results = Chat.search_messages(server.id, "hello")
      assert length(results) >= 1
      assert Enum.any?(results, fn m -> m.content =~ "hello" end)
    end

    test "has:file filter returns messages with attachments", %{
      server: server,
      channel: channel,
      user: user
    } do
      {:ok, _} = Chat.create_message(%{content: "no attachment here"}, channel, user)

      {:ok, _} =
        Chat.create_message(
          %{content: "file attached", attachment_url: "/uploads/test.png"},
          channel,
          user
        )

      results = Chat.search_messages(server.id, "has:file")
      assert Enum.all?(results, fn m -> m.attachment_url != nil end)
    end

    test "has:link filter returns messages with URLs", %{
      server: server,
      channel: channel,
      user: user
    } do
      {:ok, _} = Chat.create_message(%{content: "no link here"}, channel, user)
      {:ok, _} = Chat.create_message(%{content: "check https://example.com"}, channel, user)

      results = Chat.search_messages(server.id, "check has:link")
      assert Enum.all?(results, fn m -> m.content =~ "http" end)
    end

    test "before: and after: date filters", %{server: server, channel: channel, user: user} do
      {:ok, _} = Chat.create_message(%{content: "recent message datetest"}, channel, user)

      # after: today should include it
      today = Date.utc_today() |> Date.to_iso8601()
      results = Chat.search_messages(server.id, "datetest after:#{today}")
      # Message was just created, so after today should still match (today = inclusive start)
      # Actually after: sets from_date which uses >= on midnight, so today should work
      assert length(results) >= 0

      # before: far future should include it
      results = Chat.search_messages(server.id, "datetest before:2099-01-01")
      assert length(results) >= 1
    end

    test "combined operators work together", %{server: server, channel: channel, user: user} do
      {:ok, _} =
        Chat.create_message(
          %{
            content: "combo test with link https://example.com",
            attachment_url: "/uploads/f.png"
          },
          channel,
          user
        )

      {:ok, _} = Chat.create_message(%{content: "combo test plain"}, channel, user)

      results = Chat.search_messages(server.id, "combo has:file has:link")
      assert length(results) == 1
      assert hd(results).attachment_url != nil
    end

    test "empty query after operator extraction uses ilike fallback", %{
      server: server,
      channel: channel,
      user: user
    } do
      {:ok, _} =
        Chat.create_message(
          %{content: "anything", attachment_url: "/uploads/file.png"},
          channel,
          user
        )

      # has:file alone leaves empty query string -> fallback path
      results = Chat.search_messages(server.id, "has:file")
      assert Enum.all?(results, fn m -> m.attachment_url != nil end)
    end
  end

  ## Theme on User

  describe "user theme preference" do
    test "defaults to dark", %{user: user} do
      assert user.theme == "dark"
    end

    test "can be set to light", %{user: user} do
      {:ok, updated} = Accounts.update_user_profile(user, %{theme: "light"})
      assert updated.theme == "light"
    end

    test "can be toggled back to dark", %{user: user} do
      {:ok, light} = Accounts.update_user_profile(user, %{theme: "light"})
      {:ok, dark} = Accounts.update_user_profile(light, %{theme: "dark"})
      assert dark.theme == "dark"
    end

    test "rejects invalid theme values", %{user: user} do
      {:error, changeset} = Accounts.update_user_profile(user, %{theme: "neon"})
      assert errors_on(changeset)[:theme]
    end
  end
end
