defmodule ChatAppWeb.Api.ChannelController do
  use ChatAppWeb, :controller

  alias ChatApp.Chat
  alias ChatApp.Chat.Permissions
  import ChatAppWeb.Api.ApiHelpers

  def index(conn, %{"server_id" => server_id}) do
    user = conn.assigns.current_user

    case require_membership(user, server_id) do
      {:ok, _membership} ->
        channels = Chat.list_channels(server_id)
        json(conn, %{data: Enum.map(channels, &serialize_channel/1)})

      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})
    end
  end

  def create(conn, %{"server_id" => server_id} = params) do
    user = conn.assigns.current_user

    case require_membership(user, server_id) do
      {:ok, membership} ->
        perms = membership.role.permissions

        if Permissions.has?(perms, Permissions.manage_channels()) do
          server = Chat.get_server!(server_id)
          attrs = %{"name" => params["name"], "type" => params["type"] || "text"}

          case Chat.create_channel(attrs, server, user.id) do
            {:ok, channel} ->
              conn |> put_status(201) |> json(%{data: serialize_channel(channel)})

            {:error, changeset} ->
              conn |> put_status(422) |> json(%{errors: format_changeset_errors(changeset)})
          end
        else
          conn
          |> put_status(403)
          |> json(%{error: "missing_permission", detail: "manage_channels"})
        end

      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})
    end
  rescue
    Ecto.NoResultsError ->
      conn |> put_status(404) |> json(%{error: "not_found"})
  end
end
