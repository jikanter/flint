defmodule ChatAppWeb.VanityInviteController do
  use ChatAppWeb, :controller

  alias ChatApp.Chat

  def show(conn, %{"slug" => slug}) do
    case Chat.get_server_by_vanity_slug(slug) do
      nil ->
        conn
        |> put_status(:not_found)
        |> put_view(ChatAppWeb.ErrorHTML)
        |> render("404.html")

      server ->
        redirect(conn, to: ~p"/invite/#{server.invite_code}")
    end
  end
end
