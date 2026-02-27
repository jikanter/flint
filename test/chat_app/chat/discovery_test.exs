defmodule ChatApp.Chat.DiscoveryTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Chat

  import ChatApp.AccountsFixtures
  import ChatApp.ChatFixtures

  describe "list_discoverable_servers/1" do
    test "returns only discoverable servers" do
      user = user_fixture()
      {server, _} = server_fixture(user, %{name: "Public Server"})

      # Make server discoverable
      server
      |> Ecto.Changeset.change(%{discoverable: true, category: "gaming", member_count: 10})
      |> ChatApp.Repo.update!()

      {_private, _} = server_fixture(user, %{name: "Private Server"})

      servers = Chat.list_discoverable_servers()
      assert length(servers) == 1
      assert hd(servers).name == "Public Server"
    end

    test "filters by category" do
      user = user_fixture()

      for {name, cat} <- [{"Gaming", "gaming"}, {"Music", "music"}] do
        {s, _} = server_fixture(user, %{name: name})

        s
        |> Ecto.Changeset.change(%{discoverable: true, category: cat})
        |> ChatApp.Repo.update!()
      end

      gaming = Chat.list_discoverable_servers(category: "gaming")
      assert length(gaming) == 1
      assert hd(gaming).name == "Gaming"
    end

    test "filters by search" do
      user = user_fixture()
      {s, _} = server_fixture(user, %{name: "Elixir Hub"})

      s
      |> Ecto.Changeset.change(%{
        discoverable: true,
        description: "A community for Elixir developers"
      })
      |> ChatApp.Repo.update!()

      results = Chat.list_discoverable_servers(search: "Elixir")
      assert length(results) == 1
    end
  end

  describe "update_member_count/1" do
    test "returns correct count" do
      user = user_fixture()
      {server, _} = server_fixture(user)

      count = Chat.update_member_count(server.id)
      # Owner membership is created by create_server
      assert count == 1
    end
  end

  describe "invite_stats/1" do
    test "returns empty map for no tracked invites" do
      user = user_fixture()
      {server, _} = server_fixture(user)

      stats = Chat.invite_stats(server.id)
      assert stats == %{}
    end
  end
end
