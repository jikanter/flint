defmodule ChatApp.ChatFixtures do
  @moduledoc """
  Test helpers for creating Chat context entities
  (servers, channels, messages, custom emojis, etc.).
  """

  alias ChatApp.Chat
  import ChatApp.AccountsFixtures

  def server_fixture(user \\ nil, attrs \\ %{}) do
    user = user || user_fixture()
    attrs = Enum.into(attrs, %{name: "Test Server #{System.unique_integer([:positive])}"})
    {:ok, server} = Chat.create_server(attrs, user)
    {server, user}
  end

  def channel_fixture(server, attrs \\ %{}) do
    attrs =
      Enum.into(attrs, %{
        name: "test-channel-#{System.unique_integer([:positive])}",
        type: "text",
        position: 0
      })

    {:ok, channel} = Chat.create_channel(attrs, server)
    channel
  end

  def message_fixture(channel, user, attrs \\ %{}) do
    attrs = Enum.into(attrs, %{"content" => "Test message #{System.unique_integer([:positive])}"})
    {:ok, message} = Chat.create_message(attrs, channel, user)
    message
  end

  def custom_emoji_fixture(server, user \\ nil, attrs \\ %{}) do
    user = user || user_fixture()

    attrs =
      Enum.into(attrs, %{
        name: "emoji_#{System.unique_integer([:positive])}",
        image_path: "/uploads/emoji/test.png",
        server_id: server.id,
        uploaded_by: user.id
      })

    {:ok, emoji} = Chat.create_custom_emoji(attrs)
    emoji
  end

  def link_preview_fixture(message, attrs \\ %{}) do
    url = Map.get(attrs, :url, "https://example.com/#{System.unique_integer([:positive])}")

    metadata = %{
      title: Map.get(attrs, :title, "Example Title"),
      description: Map.get(attrs, :description, "Example description"),
      image_url: Map.get(attrs, :image_url, "https://example.com/img.png")
    }

    {:ok, preview} = Chat.create_link_preview(message.id, url, metadata)
    preview
  end
end
