defmodule ChatAppWeb.PageControllerTest do
  use ChatAppWeb.ConnCase

  test "GET / renders landing page for unauthenticated users", %{conn: conn} do
    conn = get(conn, ~p"/")
    response = html_response(conn, 200)
    assert response =~ "Flint"
  end
end
