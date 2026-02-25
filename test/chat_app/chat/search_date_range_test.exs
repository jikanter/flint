defmodule ChatApp.Chat.SearchDateRangeTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.{Chat, Accounts}
  import Ecto.Query

  setup do
    {:ok, user} =
      Accounts.register_user(%{
        email: "test@example.com",
        username: "testuser",
        password: "validpassword123"
      })

    {:ok, server} = Chat.create_server(%{name: "Test Server"}, user)
    channel = hd(Chat.list_channels(server.id))

    # Create messages at different times
    {:ok, old_msg} =
      Chat.create_message(%{content: "old searchable message"}, channel, user)

    # Manually backdate it
    old_time = ~U[2025-01-15 12:00:00Z]

    ChatApp.Repo.update_all(
      from(m in Chat.Message, where: m.id == ^old_msg.id),
      set: [inserted_at: old_time]
    )

    {:ok, new_msg} =
      Chat.create_message(%{content: "new searchable message"}, channel, user)

    %{server: server, channel: channel, user: user, old_msg: old_msg, new_msg: new_msg}
  end

  test "filters messages by from_date", %{server: server} do
    results = Chat.search_messages(server.id, "searchable", from_date: ~D[2026-01-01])
    assert length(results) == 1
    assert hd(results).content =~ "new"
  end

  test "filters messages by to_date", %{server: server} do
    results = Chat.search_messages(server.id, "searchable", to_date: ~D[2025-12-31])
    assert length(results) == 1
    assert hd(results).content =~ "old"
  end

  test "filters messages by both from_date and to_date", %{server: server} do
    results =
      Chat.search_messages(server.id, "searchable",
        from_date: ~D[2025-01-01],
        to_date: ~D[2025-12-31]
      )

    assert length(results) == 1
    assert hd(results).content =~ "old"
  end

  test "returns all results when no date filter", %{server: server} do
    results = Chat.search_messages(server.id, "searchable")
    assert length(results) == 2
  end
end
