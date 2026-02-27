defmodule ChatAppWeb.Api.UserController do
  use ChatAppWeb, :controller

  import ChatAppWeb.Api.ApiHelpers

  def me(conn, _params) do
    user = conn.assigns.current_user
    json(conn, %{data: serialize_user(user)})
  end
end
