defmodule ChatApp.Moderation.NsfwTest do
  use ChatApp.DataCase

  alias ChatApp.Chat
  alias ChatApp.Chat.Channel

  describe "NSFW channel" do
    setup do
      user = ChatApp.AccountsFixtures.user_fixture()
      {:ok, server} = Chat.create_server(%{name: "Test Server"}, user)
      %{server: server, user: user}
    end

    test "channel defaults to nsfw: false", %{server: server} do
      {:ok, channel} = Chat.create_channel(%{name: "test", type: "text"}, server)
      refute channel.nsfw
    end

    test "can create an NSFW channel", %{server: server} do
      {:ok, channel} = Chat.create_channel(%{name: "adult", type: "text", nsfw: true}, server)
      assert channel.nsfw == true
    end

    test "can update channel to NSFW", %{server: server} do
      {:ok, channel} = Chat.create_channel(%{name: "test", type: "text"}, server)
      {:ok, updated} = Chat.update_channel(channel, %{nsfw: true})
      assert updated.nsfw == true
    end

    test "nsfw field is included in changeset", _context do
      changeset = Channel.changeset(%Channel{}, %{name: "test", nsfw: true})
      assert changeset.changes[:nsfw] == true
    end
  end
end
