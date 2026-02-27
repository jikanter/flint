defmodule ChatAppWeb.Api.MessageController do
  use ChatAppWeb, :controller

  alias ChatApp.Chat
  alias ChatApp.Chat.Permissions
  import ChatAppWeb.Api.ApiHelpers

  def index(conn, %{"channel_id" => channel_id} = params) do
    user = conn.assigns.current_user
    channel = Chat.get_channel!(channel_id)

    case require_membership(user, channel.server_id) do
      {:ok, _membership} ->
        opts =
          []
          |> maybe_add_opt(:limit, params["limit"])
          |> maybe_add_opt(:before_id, params["before"])

        messages = Chat.list_messages(channel_id, opts)
        json(conn, %{data: Enum.map(messages, &serialize_message/1)})

      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})
    end
  rescue
    Ecto.NoResultsError ->
      conn |> put_status(404) |> json(%{error: "not_found"})
  end

  def create(conn, %{"channel_id" => channel_id} = params) do
    user = conn.assigns.current_user
    channel = Chat.get_channel!(channel_id)

    case require_membership(user, channel.server_id) do
      {:ok, membership} ->
        perms = membership.role.permissions

        if Permissions.has?(perms, Permissions.send_messages()) do
          attrs = %{"content" => params["content"]}

          case Chat.create_message(attrs, channel, user) do
            {:ok, message} ->
              ChatAppWeb.Endpoint.broadcast("channel:#{channel_id}", "new_message", %{
                message: message
              })

              conn |> put_status(201) |> json(%{data: serialize_message(message)})

            {:error, changeset} ->
              conn |> put_status(422) |> json(%{errors: format_changeset_errors(changeset)})
          end
        else
          conn |> put_status(403) |> json(%{error: "missing_permission", detail: "send_messages"})
        end

      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})
    end
  rescue
    Ecto.NoResultsError ->
      conn |> put_status(404) |> json(%{error: "not_found"})
  end

  def update(conn, %{"channel_id" => channel_id, "id" => message_id} = params) do
    user = conn.assigns.current_user
    message = Chat.get_message!(message_id)
    channel = Chat.get_channel!(channel_id)

    cond do
      message.channel_id != channel.id ->
        conn |> put_status(404) |> json(%{error: "not_found"})

      message.user_id != user.id ->
        conn |> put_status(403) |> json(%{error: "not_message_author"})

      true ->
        case Chat.update_message(message, %{"content" => params["content"]}) do
          {:ok, updated} ->
            ChatAppWeb.Endpoint.broadcast("channel:#{channel_id}", "message_updated", %{
              message: updated
            })

            json(conn, %{data: serialize_message(updated)})

          {:error, changeset} ->
            conn |> put_status(422) |> json(%{errors: format_changeset_errors(changeset)})
        end
    end
  rescue
    Ecto.NoResultsError ->
      conn |> put_status(404) |> json(%{error: "not_found"})
  end

  def delete(conn, %{"channel_id" => channel_id, "id" => message_id}) do
    user = conn.assigns.current_user
    message = Chat.get_message!(message_id)
    channel = Chat.get_channel!(channel_id)

    case require_membership(user, channel.server_id) do
      {:ok, membership} ->
        perms = membership.role.permissions
        is_author = message.user_id == user.id
        can_manage = Permissions.has?(perms, Permissions.manage_messages())

        cond do
          message.channel_id != channel.id ->
            conn |> put_status(404) |> json(%{error: "not_found"})

          is_author or can_manage ->
            case Chat.delete_message(message, user.id, channel.server_id) do
              {:ok, _} ->
                ChatAppWeb.Endpoint.broadcast("channel:#{channel_id}", "message_deleted", %{
                  id: message.id
                })

                conn |> put_status(204) |> text("")

              {:error, _} ->
                conn |> put_status(500) |> json(%{error: "delete_failed"})
            end

          true ->
            conn |> put_status(403) |> json(%{error: "missing_permission"})
        end

      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})
    end
  rescue
    Ecto.NoResultsError ->
      conn |> put_status(404) |> json(%{error: "not_found"})
  end

  defp maybe_add_opt(opts, _key, nil), do: opts

  defp maybe_add_opt(opts, :limit, value) do
    case Integer.parse(value) do
      {n, _} when n > 0 and n <= 100 -> Keyword.put(opts, :limit, n)
      _ -> opts
    end
  end

  defp maybe_add_opt(opts, :before_id, value) do
    case Integer.parse(value) do
      {n, _} -> Keyword.put(opts, :before_id, n)
      _ -> opts
    end
  end
end
