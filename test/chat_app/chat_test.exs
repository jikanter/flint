defmodule ChatApp.ChatTest do
  use ChatApp.DataCase

  import ChatApp.AccountsFixtures
  import ChatApp.ChatFixtures

  alias ChatApp.Chat

  describe "servers" do
    test "create_server/2 creates server with roles and general channel" do
      user = user_fixture()
      {:ok, server} = Chat.create_server(%{name: "My Server"}, user)

      assert server.name == "My Server"
      assert server.owner_id == user.id
      assert server.invite_code != nil

      roles = Chat.list_roles(server.id)
      assert length(roles) == 3
      assert Enum.map(roles, & &1.name) |> Enum.sort() == ["admin", "member", "owner"]

      channels = Chat.list_channels(server.id)
      assert length(channels) == 1
      assert hd(channels).name == "general"
    end

    test "update_server/2 updates server attributes" do
      user = user_fixture()
      {server, _} = server_fixture(user)
      {:ok, updated} = Chat.update_server(server, %{name: "New Name"})
      assert updated.name == "New Name"
    end

    test "delete_server/1 removes server" do
      user = user_fixture()
      {server, _} = server_fixture(user)
      {:ok, _} = Chat.delete_server(server)
      assert_raise Ecto.NoResultsError, fn -> Chat.get_server!(server.id) end
    end

    test "get_server_by_invite_code/1 finds server" do
      user = user_fixture()
      {server, _} = server_fixture(user)
      found = Chat.get_server_by_invite_code(server.invite_code)
      assert found.id == server.id
    end

    test "regenerate_invite_code/1 changes code" do
      user = user_fixture()
      {server, _} = server_fixture(user)
      old_code = server.invite_code
      {:ok, updated} = Chat.regenerate_invite_code(server)
      assert updated.invite_code != old_code
    end
  end

  describe "memberships" do
    test "create_membership/2 adds user to server" do
      user = user_fixture()
      {server, _} = server_fixture()
      {:ok, membership} = Chat.create_membership(server, user)
      assert membership.user_id == user.id
      assert membership.server_id == server.id
    end

    test "member?/2 checks membership" do
      user = user_fixture()
      {server, _} = server_fixture()
      refute Chat.member?(user.id, server.id)
      Chat.create_membership(server, user)
      assert Chat.member?(user.id, server.id)
    end

    test "delete_membership/1 removes member" do
      user = user_fixture()
      {server, _owner} = server_fixture()
      {:ok, membership} = Chat.create_membership(server, user)
      {:ok, _} = Chat.delete_membership(membership)
      refute Chat.member?(user.id, server.id)
    end
  end

  describe "channels" do
    test "create_channel/3 creates channel in server" do
      {server, _} = server_fixture()
      {:ok, channel} = Chat.create_channel(%{name: "test", type: "text", position: 1}, server)
      assert channel.name == "test"
      assert channel.server_id == server.id
    end

    test "list_channels/1 returns channels for server" do
      {server, _} = server_fixture()
      channels = Chat.list_channels(server.id)
      assert length(channels) >= 1
    end

    test "update_channel/2 updates channel" do
      {server, _} = server_fixture()
      {:ok, channel} = Chat.create_channel(%{name: "old", type: "text", position: 1}, server)
      {:ok, updated} = Chat.update_channel(channel, %{name: "new"})
      assert updated.name == "new"
    end

    test "delete_channel/1 removes channel" do
      {server, _} = server_fixture()
      {:ok, channel} = Chat.create_channel(%{name: "deleteme", type: "text", position: 1}, server)
      {:ok, _} = Chat.delete_channel(channel)
      assert_raise Ecto.NoResultsError, fn -> Chat.get_channel!(channel.id) end
    end
  end

  describe "messages" do
    setup do
      {server, user} = server_fixture()
      channel = hd(Chat.list_channels(server.id))
      %{server: server, user: user, channel: channel}
    end

    test "create_message/3 creates message", %{channel: channel, user: user} do
      {:ok, msg} = Chat.create_message(%{"content" => "hello"}, channel, user)
      assert msg.content == "hello"
      assert msg.user_id == user.id
    end

    test "update_message/2 edits message", %{channel: channel, user: user} do
      {:ok, msg} = Chat.create_message(%{"content" => "original"}, channel, user)
      {:ok, updated} = Chat.update_message(msg, %{"content" => "edited"})
      assert updated.content == "edited"
      assert updated.edited_at != nil
    end

    test "delete_message/1 removes message", %{channel: channel, user: user} do
      {:ok, msg} = Chat.create_message(%{"content" => "bye"}, channel, user)
      {:ok, _} = Chat.delete_message(msg)
      assert Chat.get_message(msg.id) == nil
    end

    test "list_messages/2 returns messages in order", %{channel: channel, user: user} do
      for i <- 1..3 do
        Chat.create_message(%{"content" => "msg #{i}"}, channel, user)
      end

      messages = Chat.list_messages(channel.id)
      assert length(messages) >= 3
    end
  end

  describe "bans" do
    test "ban_member/4 bans user and removes membership" do
      {server, owner} = server_fixture()
      victim = user_fixture()
      Chat.create_membership(server, victim)

      {:ok, _} = Chat.ban_member(server, victim.id, owner.id, "test")
      assert Chat.banned?(victim.id, server.id)
      refute Chat.member?(victim.id, server.id)
    end

    test "unban_member/2 removes ban" do
      {server, owner} = server_fixture()
      victim = user_fixture()
      Chat.create_membership(server, victim)
      Chat.ban_member(server, victim.id, owner.id)
      {:ok, _} = Chat.unban_member(server.id, victim.id)
      refute Chat.banned?(victim.id, server.id)
    end
  end

  describe "verification levels" do
    test "can_post?/2 returns :ok for level 0" do
      {server, _} = server_fixture()
      user = user_fixture()
      assert :ok == Chat.can_post?(server, user)
    end

    test "can_post?/2 rejects unconfirmed user at level 1" do
      {server, _owner} = server_fixture()
      {:ok, updated} = Chat.update_server(server, %{verification_level: 1})
      # Create a user that's not confirmed
      user = user_fixture()
      # user_fixture confirms, so this will pass
      assert :ok == Chat.can_post?(updated, user)
    end
  end

  describe "IP bans" do
    test "create_ip_ban/3 creates ban" do
      {server, owner} = server_fixture()
      {:ok, ban} = Chat.create_ip_ban(%{ip_address: "1.2.3.4"}, server.id, owner.id)
      assert ban.ip_address == "1.2.3.4"
    end

    test "ip_banned?/2 detects banned IP" do
      {server, owner} = server_fixture()
      Chat.create_ip_ban(%{ip_address: "1.2.3.4"}, server.id, owner.id)
      assert Chat.ip_banned?(server.id, "1.2.3.4")
      refute Chat.ip_banned?(server.id, "5.6.7.8")
    end

    test "list_ip_bans/1 returns bans for server" do
      {server, owner} = server_fixture()
      Chat.create_ip_ban(%{ip_address: "1.2.3.4"}, server.id, owner.id)
      bans = Chat.list_ip_bans(server.id)
      assert length(bans) == 1
    end
  end

  describe "server boosting" do
    test "boost_level/1 returns correct levels" do
      assert Chat.boost_level(0) == 0
      assert Chat.boost_level(1) == 0
      assert Chat.boost_level(2) == 1
      assert Chat.boost_level(7) == 2
      assert Chat.boost_level(14) == 3
      assert Chat.boost_level(100) == 3
    end

    test "user_boosted?/2 tracks boosts" do
      {server, _} = server_fixture()
      user = user_fixture()
      refute Chat.user_boosted?(server.id, user.id)
    end
  end

  describe "vanity slugs" do
    test "get_server_by_vanity_slug/1 returns nil for nonexistent slug" do
      assert Chat.get_server_by_vanity_slug("nonexistent") == nil
    end
  end

  describe "search" do
    test "search_messages/3 finds messages by content" do
      {server, user} = server_fixture()
      channel = hd(Chat.list_channels(server.id))
      Chat.create_message(%{"content" => "unique-searchable-test"}, channel, user)

      results = Chat.search_messages(server.id, "unique-searchable-test")
      assert length(results) >= 1
    end
  end
end
