defmodule ChatApp.Chat.MessageVersionTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Chat
  alias ChatApp.Chat.MessageVersion

  import ChatApp.ChatFixtures

  setup do
    {server, user} = server_fixture()
    channels = Chat.list_channels(server.id)
    channel = hd(channels)
    %{server: server, user: user, channel: channel}
  end

  describe "MessageVersion changeset" do
    test "valid with required attributes" do
      changeset =
        MessageVersion.changeset(%MessageVersion{}, %{
          content: "old content",
          edited_at: DateTime.utc_now(:second),
          message_id: 1
        })

      assert changeset.valid?
    end

    test "requires content" do
      changeset =
        MessageVersion.changeset(%MessageVersion{}, %{
          edited_at: DateTime.utc_now(:second),
          message_id: 1
        })

      assert %{content: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires edited_at" do
      changeset =
        MessageVersion.changeset(%MessageVersion{}, %{
          content: "old",
          message_id: 1
        })

      assert %{edited_at: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires message_id" do
      changeset =
        MessageVersion.changeset(%MessageVersion{}, %{
          content: "old",
          edited_at: DateTime.utc_now(:second)
        })

      assert %{message_id: ["can't be blank"]} = errors_on(changeset)
    end
  end

  describe "update_message/2 creates versions" do
    test "saves a version with original content before edit", %{channel: channel, user: user} do
      message = message_fixture(channel, user, %{"content" => "original text"})

      {:ok, updated} = Chat.update_message(message, %{"content" => "edited text"})

      assert updated.content == "edited text"

      versions = Chat.list_message_versions(message.id)
      assert length(versions) == 1
      assert hd(versions).content == "original text"
    end

    test "sets edited_at on the updated message", %{channel: channel, user: user} do
      message = message_fixture(channel, user)
      assert is_nil(message.edited_at)

      {:ok, updated} = Chat.update_message(message, %{"content" => "new content"})
      assert updated.edited_at != nil
    end

    test "accumulates versions on multiple edits", %{channel: channel, user: user} do
      message = message_fixture(channel, user, %{"content" => "v1"})

      {:ok, msg2} = Chat.update_message(message, %{"content" => "v2"})
      {:ok, _msg3} = Chat.update_message(msg2, %{"content" => "v3"})

      versions = Chat.list_message_versions(message.id)
      assert length(versions) == 2

      contents = Enum.map(versions, & &1.content)
      assert "v1" in contents
      assert "v2" in contents
    end

    test "version edited_at uses message.inserted_at for first edit", %{
      channel: channel,
      user: user
    } do
      message = message_fixture(channel, user, %{"content" => "first"})

      {:ok, _} = Chat.update_message(message, %{"content" => "second"})

      [version] = Chat.list_message_versions(message.id)
      assert version.edited_at == message.inserted_at
    end

    test "version edited_at uses message.edited_at for subsequent edits", %{
      channel: channel,
      user: user
    } do
      message = message_fixture(channel, user, %{"content" => "v1"})

      {:ok, msg2} = Chat.update_message(message, %{"content" => "v2"})
      {:ok, _msg3} = Chat.update_message(msg2, %{"content" => "v3"})

      versions = Chat.list_message_versions(message.id)
      v2_version = Enum.find(versions, &(&1.content == "v2"))
      assert v2_version.edited_at == msg2.edited_at
    end
  end

  describe "list_message_versions/1" do
    test "returns versions ordered by edited_at descending", %{channel: channel, user: user} do
      message = message_fixture(channel, user, %{"content" => "v1"})

      {:ok, msg2} = Chat.update_message(message, %{"content" => "v2"})
      {:ok, _msg3} = Chat.update_message(msg2, %{"content" => "v3"})

      versions = Chat.list_message_versions(message.id)
      edited_ats = Enum.map(versions, & &1.edited_at)

      assert edited_ats == Enum.sort(edited_ats, {:desc, DateTime})
    end

    test "returns empty list for message with no edits", %{channel: channel, user: user} do
      message = message_fixture(channel, user)
      assert Chat.list_message_versions(message.id) == []
    end

    test "returns empty list for non-existent message" do
      assert Chat.list_message_versions(-1) == []
    end
  end
end
