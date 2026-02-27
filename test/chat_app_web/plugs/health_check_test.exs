defmodule ChatAppWeb.Plugs.HealthCheckTest do
  use ChatAppWeb.ConnCase, async: true

  test "GET /health returns 200 JSON", %{conn: conn} do
    conn = get(conn, "/health")
    assert json_response(conn, 200) == %{"status" => "ok"}
  end
end
