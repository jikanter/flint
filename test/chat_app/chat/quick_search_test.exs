defmodule ChatApp.Chat.QuickSearchTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.{Chat, Accounts}

  setup do
    {:ok, user} =
      Accounts.register_user(%{
        email: "quick@example.com",
        username: "quickuser",
        password: "validpassword123"
      })

    {:ok, server} = Chat.create_server(%{name: "Quick Server"}, user)
    channel = hd(Chat.list_channels(server.id))

    %{server: server, channel: channel, user: user}
  end

  describe "quick_search/2" do
    test "finds servers by name", %{user: user} do
      results = Chat.quick_search(user.id, "Quick")
      assert Enum.any?(results, fn r -> r.type == "server" && r.name == "Quick Server" end)
    end

    test "finds channels by name", %{user: user, channel: channel} do
      results = Chat.quick_search(user.id, channel.name)
      assert Enum.any?(results, fn r -> r.type == "channel" end)
    end

    test "returns empty for non-matching query", %{user: user} do
      results = Chat.quick_search(user.id, "zzzznonexistent")
      assert results == []
    end

    test "is case-insensitive", %{user: user} do
      results = Chat.quick_search(user.id, "quick")
      assert Enum.any?(results, fn r -> r.type == "server" end)
    end
  end

  describe "mark_server_read/2" do
    test "marks all channels as read", %{user: user, server: server} do
      {:ok, _} = Chat.mark_server_read(user.id, server.id)

      # Unread counts should be 0 for all channels
      counts = Chat.unread_counts_for_server(user.id, server.id)
      assert Enum.all?(counts, fn {_ch, count} -> count == 0 end)
    end
  end
end
