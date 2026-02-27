defmodule ChatAppWeb.Api.ServerController do
  use ChatAppWeb, :controller

  alias ChatApp.Chat
  import ChatAppWeb.Api.ApiHelpers

  def index(conn, _params) do
    user = conn.assigns.current_user
    servers = Chat.list_servers_for_user(user.id)
    json(conn, %{data: Enum.map(servers, &serialize_server/1)})
  end

  def show(conn, %{"id" => id}) do
    user = conn.assigns.current_user

    case require_membership(user, id) do
      {:ok, _membership} ->
        server = Chat.get_server!(id)
        json(conn, %{data: serialize_server(server)})

      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})
    end
  rescue
    Ecto.NoResultsError ->
      conn |> put_status(404) |> json(%{error: "not_found"})
  end
end
