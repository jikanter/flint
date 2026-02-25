defmodule ChatApp.Chat.LinkPreviewTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Chat
  alias ChatApp.Chat.LinkPreview

  import ChatApp.ChatFixtures

  setup do
    {server, user} = server_fixture()
    channels = Chat.list_channels(server.id)
    channel = hd(channels)
    message = message_fixture(channel, user)
    %{message: message, channel: channel, user: user}
  end

  describe "LinkPreview changeset" do
    test "valid with url and message_id" do
      changeset =
        LinkPreview.changeset(%LinkPreview{}, %{
          url: "https://example.com",
          message_id: 1
        })

      assert changeset.valid?
    end

    test "requires url" do
      changeset = LinkPreview.changeset(%LinkPreview{}, %{message_id: 1})
      assert %{url: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires message_id" do
      changeset = LinkPreview.changeset(%LinkPreview{}, %{url: "https://example.com"})
      assert %{message_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "accepts optional title, description, and image_url" do
      changeset =
        LinkPreview.changeset(%LinkPreview{}, %{
          url: "https://example.com",
          message_id: 1,
          title: "Title",
          description: "Desc",
          image_url: "https://example.com/img.png"
        })

      assert changeset.valid?
    end
  end

  describe "create_link_preview/3" do
    test "creates a preview with metadata", %{message: message} do
      metadata = %{
        title: "Example",
        description: "A page",
        image_url: "https://example.com/og.png"
      }

      assert {:ok, preview} =
               Chat.create_link_preview(message.id, "https://example.com", metadata)

      assert preview.url == "https://example.com"
      assert preview.title == "Example"
      assert preview.description == "A page"
      assert preview.image_url == "https://example.com/og.png"
      assert preview.message_id == message.id
    end

    test "creates a preview with nil metadata fields", %{message: message} do
      assert {:ok, preview} = Chat.create_link_preview(message.id, "https://bare.com", %{})
      assert preview.url == "https://bare.com"
      assert is_nil(preview.title)
      assert is_nil(preview.description)
    end

    test "duplicate url for same message uses on_conflict: :nothing", %{message: message} do
      metadata = %{title: "First"}

      assert {:ok, _} = Chat.create_link_preview(message.id, "https://dup.com", metadata)

      assert {:ok, _} =
               Chat.create_link_preview(message.id, "https://dup.com", %{title: "Second"})

      previews = Chat.get_link_previews(message.id)
      dup_previews = Enum.filter(previews, &(&1.url == "https://dup.com"))
      assert length(dup_previews) == 1
    end

    test "same url on different messages is allowed", %{
      message: message,
      channel: channel,
      user: user
    } do
      message2 = message_fixture(channel, user, %{"content" => "another message"})

      assert {:ok, _} = Chat.create_link_preview(message.id, "https://shared.com", %{})
      assert {:ok, _} = Chat.create_link_preview(message2.id, "https://shared.com", %{})
    end
  end

  describe "get_link_previews/1" do
    test "returns all previews for a message", %{message: message} do
      Chat.create_link_preview(message.id, "https://a.com", %{title: "A"})
      Chat.create_link_preview(message.id, "https://b.com", %{title: "B"})

      previews = Chat.get_link_previews(message.id)
      assert length(previews) == 2
      urls = Enum.map(previews, & &1.url)
      assert "https://a.com" in urls
      assert "https://b.com" in urls
    end

    test "returns empty list for message with no previews", %{channel: channel, user: user} do
      msg = message_fixture(channel, user)
      assert Chat.get_link_previews(msg.id) == []
    end

    test "does not return previews from other messages", %{
      message: message,
      channel: channel,
      user: user
    } do
      other = message_fixture(channel, user)
      Chat.create_link_preview(message.id, "https://mine.com", %{})
      Chat.create_link_preview(other.id, "https://theirs.com", %{})

      previews = Chat.get_link_previews(message.id)
      assert length(previews) == 1
      assert hd(previews).url == "https://mine.com"
    end
  end

  describe "link previews are preloaded on messages" do
    test "create_message preloads empty link_previews", %{channel: channel, user: user} do
      msg = message_fixture(channel, user)
      assert msg.link_previews == []
    end

    test "get_message! includes link_previews", %{message: message} do
      Chat.create_link_preview(message.id, "https://loaded.com", %{title: "Loaded"})

      loaded = Chat.get_message!(message.id)
      assert length(loaded.link_previews) == 1
      assert hd(loaded.link_previews).url == "https://loaded.com"
    end
  end
end
