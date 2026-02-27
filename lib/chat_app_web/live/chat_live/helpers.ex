defmodule ChatAppWeb.ChatLive.Helpers do
  @moduledoc """
  Pure helper functions extracted from ChatLive to reduce module size.
  These are stateless functions used in templates and event handlers.
  """

  alias ChatApp.Chat.Permissions
  alias ChatApp.Moderation

  @doc "Returns the display name for a member (nickname if set, else username)."
  def display_name(member) do
    cond do
      is_binary(member.nickname) and member.nickname != "" -> member.nickname
      is_binary(member.user.username) -> member.user.username
      true -> member.user.email
    end
  end

  @doc "Generates typing indicator text from a map of typing users."
  def typing_indicator_text(typing_users) do
    names = typing_users |> Map.values() |> Enum.map(& &1.username)

    case names do
      [] -> nil
      [one] -> "#{one} is typing"
      [a, b] -> "#{a} and #{b} are typing"
      [a, b | rest] -> "#{a}, #{b}, and #{length(rest)} more are typing"
    end
  end

  @doc "Returns the uppercase first character of a server name."
  def server_initial(name) do
    name
    |> String.trim()
    |> String.first()
    |> case do
      nil -> "?"
      char -> String.upcase(char)
    end
  end

  @doc "Checks if the user can modify (edit/delete) a message."
  def can_modify_message?(message, user, membership) do
    message.user_id == user.id ||
      has_permission?(membership, Permissions.manage_messages())
  end

  @doc "Public wrapper for permission checking, usable in templates."
  def has_permission_for?(membership, flag) do
    has_permission?(membership, flag)
  end

  @doc "Groups reactions by emoji with counts and user_ids."
  def grouped_reactions(reactions) do
    reactions
    |> Enum.group_by(& &1.emoji)
    |> Enum.map(fn {emoji, rxns} ->
      %{emoji: emoji, count: length(rxns), user_ids: Enum.map(rxns, & &1.user_id)}
    end)
    |> Enum.sort_by(& &1.emoji)
  end

  @doc "Highlights search query matches in message content."
  def highlight_search_match(content, query) when is_binary(content) and is_binary(query) do
    query = String.trim(query)

    if query == "" do
      content
    else
      escaped_query = Regex.escape(query)

      Regex.replace(~r/(#{escaped_query})/iu, content, fn _, match ->
        escaped = match |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()

        "<mark class=\"bg-flint-ember/30 text-flint-text rounded px-0.5\">#{escaped}</mark>"
      end)
      |> Phoenix.HTML.raw()
    end
  end

  def highlight_search_match(content, _query), do: content

  @doc "Highlights @mentions in message content with role colors."
  def highlight_mentions(content, members \\ []) do
    member_map =
      members
      |> Enum.reduce(%{}, fn m, acc ->
        username = m.user.username || m.user.email
        color = if(m.role, do: m.role.color, else: "#F5EDE6")
        Map.put(acc, String.downcase(username), %{user_id: m.user.id, color: color})
      end)

    Regex.replace(~r/@(\w+)/, content, fn match, username ->
      escaped = match |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()

      case Map.get(member_map, String.downcase(username)) do
        %{user_id: user_id, color: color} ->
          "<a href=\"/profile/#{user_id}\" class=\"rounded px-0.5 no-underline hover:underline\" style=\"background: #{color}33; color: #{color};\">#{escaped}</a>"

        nil ->
          "<span class=\"rounded bg-flint-ember/30 text-flint-ember px-0.5\">#{escaped}</span>"
      end
    end)
    |> Phoenix.HTML.raw()
  end

  @doc "Parses an ISO8601 date string, returning nil on failure."
  def parse_date_param(nil), do: nil
  def parse_date_param(""), do: nil

  def parse_date_param(date_string) do
    case Date.from_iso8601(date_string) do
      {:ok, date} -> date
      _ -> nil
    end
  end

  @doc "Converts upload error atoms to human-readable strings."
  def upload_error_to_string(:too_large), do: "File is too large (max 8 MB)"
  def upload_error_to_string(:too_many_files), do: "Only one file per message"
  def upload_error_to_string(:not_accepted), do: "File type not supported"
  def upload_error_to_string(err), do: "Upload error: #{inspect(err)}"

  @doc "Checks if a user is currently timed out on a server."
  def check_timeout(server, _user) when is_nil(server), do: :ok

  def check_timeout(server, user) do
    case Moderation.get_active_timeout(server.id, user.id) do
      nil -> :ok
      timeout -> {:error, :timed_out, timeout}
    end
  end

  @doc "Checks message content against automod rules."
  def check_automod(_content, nil), do: :ok

  def check_automod(content, server) do
    case Moderation.check_automod(content, server.id) do
      {:ok, :pass} -> :ok
      {:blocked, rule} -> {:error, :automod_blocked, rule}
      {:flagged, _rule} -> :ok
    end
  end

  @doc "Formats a duration in seconds to a human-readable string."
  def format_duration(seconds) when seconds < 60, do: "#{seconds} seconds"
  def format_duration(seconds) when seconds < 3600, do: "#{div(seconds, 60)} minutes"
  def format_duration(seconds) when seconds < 86400, do: "#{div(seconds, 3600)} hours"
  def format_duration(seconds), do: "#{div(seconds, 86400)} days"

  @doc "Returns CSS grid template columns based on video participant count."
  def video_grid_style(count) when count <= 1, do: "grid-template-columns: 1fr;"
  def video_grid_style(count) when count <= 4, do: "grid-template-columns: repeat(2, 1fr);"
  def video_grid_style(count) when count <= 9, do: "grid-template-columns: repeat(3, 1fr);"
  def video_grid_style(_count), do: "grid-template-columns: repeat(4, 1fr);"

  @doc "Checks slow mode cooldown. Admins/mods bypass."
  def check_slowmode(channel, user, is_moderator) do
    if is_moderator || channel.slowmode_seconds == 0 do
      :ok
    else
      remaining = ChatApp.Chat.slowmode_remaining(channel, user.id)

      if remaining > 0 do
        {:error, :slowmode, remaining}
      else
        :ok
      end
    end
  end

  @doc "Checks if a membership has a specific permission flag."
  def has_permission?(nil, _flag), do: false

  def has_permission?(membership, flag) do
    membership.role && Permissions.has?(membership.role.permissions, flag)
  end
end
