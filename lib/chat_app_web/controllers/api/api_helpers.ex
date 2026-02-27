defmodule ChatAppWeb.Api.ApiHelpers do
  @moduledoc """
  Shared serializers and helpers for the v1 API.
  """

  alias ChatApp.Chat

  def serialize_user(user) do
    %{
      id: user.id,
      username: user.username,
      email: user.email,
      avatar_url: user.avatar_url,
      about_me: user.about_me,
      bot: Map.get(user, :bot, false),
      inserted_at: user.inserted_at
    }
  end

  def serialize_user_public(user) do
    %{
      id: user.id,
      username: user.username,
      avatar_url: user.avatar_url,
      about_me: user.about_me,
      bot: Map.get(user, :bot, false)
    }
  end

  def serialize_server(server) do
    %{
      id: server.id,
      name: server.name,
      icon_url: server.icon_url,
      owner_id: server.owner_id,
      member_count: server.member_count,
      description: server.description,
      category: server.category,
      inserted_at: server.inserted_at
    }
  end

  def serialize_channel(channel) do
    %{
      id: channel.id,
      name: channel.name,
      type: channel.type,
      position: channel.position,
      server_id: channel.server_id,
      nsfw: channel.nsfw,
      slowmode_seconds: channel.slowmode_seconds,
      inserted_at: channel.inserted_at
    }
  end

  def serialize_message(message) do
    %{
      id: message.id,
      content: message.content,
      edited_at: message.edited_at,
      attachment_url: message.attachment_url,
      attachment_filename: message.attachment_filename,
      channel_id: message.channel_id,
      user_id: message.user_id,
      reply_to_id: message.reply_to_id,
      pinned_at: message.pinned_at,
      components: message.components,
      author: if(Ecto.assoc_loaded?(message.user), do: serialize_user_public(message.user)),
      inserted_at: message.inserted_at
    }
  end

  def serialize_member(membership) do
    %{
      id: membership.id,
      user_id: membership.user_id,
      server_id: membership.server_id,
      nickname: membership.nickname,
      user: if(Ecto.assoc_loaded?(membership.user), do: serialize_user_public(membership.user)),
      role:
        if(Ecto.assoc_loaded?(membership.role),
          do: %{
            id: membership.role.id,
            name: membership.role.name,
            color: membership.role.color,
            position: membership.role.position
          }
        ),
      inserted_at: membership.inserted_at
    }
  end

  @doc """
  Formats changeset errors into a map suitable for JSON responses.
  """
  def format_changeset_errors(changeset) do
    Ecto.Changeset.traverse_errors(changeset, fn {msg, opts} ->
      Regex.replace(~r"%{(\w+)}", msg, fn _, key ->
        opts |> Keyword.get(String.to_existing_atom(key), key) |> to_string()
      end)
    end)
  end

  @doc """
  Ensures the current user is a member of the given server.
  Returns `{:ok, membership}` or `{:error, :not_member}`.
  """
  def require_membership(user, server_id) do
    case Chat.get_membership(user.id, server_id) do
      nil -> {:error, :not_member}
      membership -> {:ok, membership}
    end
  end
end
