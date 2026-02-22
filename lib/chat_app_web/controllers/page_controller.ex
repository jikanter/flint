defmodule ChatAppWeb.PageController do
  use ChatAppWeb, :controller

  def home(conn, _params) do
    if conn.assigns.current_scope && conn.assigns.current_scope.user do
      redirect(conn, to: ~p"/chat")
    else
      conn
      |> put_layout(false)
      |> render(:home)
    end
  end
end
