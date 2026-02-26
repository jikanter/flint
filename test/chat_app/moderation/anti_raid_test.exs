defmodule ChatApp.Moderation.AntiRaidTest do
  use ChatApp.DataCase

  alias ChatApp.{Chat, Moderation}

  describe "anti-raid mode" do
    setup do
      user = ChatApp.AccountsFixtures.user_fixture()
      {:ok, server} = Chat.create_server(%{name: "Raid Test Server"}, user)
      %{server: server, user: user}
    end

    test "server defaults to anti_raid_enabled: false", %{server: server} do
      server = Chat.get_server!(server.id)
      refute server.anti_raid_enabled
      refute server.raid_mode_active
    end

    test "can enable anti-raid", %{server: server} do
      {:ok, updated} = Chat.update_server(server, %{anti_raid_enabled: true})
      assert updated.anti_raid_enabled == true
    end

    test "activate_raid_mode sets raid_mode_active", %{server: server} do
      {:ok, _} = Chat.update_server(server, %{anti_raid_enabled: true})
      {:ok, activated} = Moderation.activate_raid_mode(server.id)
      assert activated.raid_mode_active == true
    end

    test "deactivate_raid_mode clears raid_mode_active", %{server: server} do
      {:ok, _} = Chat.update_server(server, %{anti_raid_enabled: true})
      {:ok, _} = Moderation.activate_raid_mode(server.id)
      {:ok, deactivated} = Moderation.deactivate_raid_mode(server.id)
      refute deactivated.raid_mode_active
    end

    test "create_membership rejects joins when raid mode is active", %{server: server} do
      {:ok, server} =
        Chat.update_server(server, %{anti_raid_enabled: true, raid_mode_active: true})

      new_user = ChatApp.AccountsFixtures.user_fixture()
      assert {:error, :raid_mode} = Chat.create_membership(server, new_user)
    end

    test "create_membership allows joins when anti-raid is disabled", %{
      server: server,
      user: _user
    } do
      {:ok, server} =
        Chat.update_server(server, %{anti_raid_enabled: false, raid_mode_active: false})

      new_user = ChatApp.AccountsFixtures.user_fixture()
      assert {:ok, _membership} = Chat.create_membership(server, new_user)
    end
  end
end
