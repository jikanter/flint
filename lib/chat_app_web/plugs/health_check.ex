defmodule ChatAppWeb.Plugs.HealthCheck do
  @moduledoc """
  Returns 200 JSON on `/health` for load balancers and container orchestrators.
  """
  import Plug.Conn

  def init(opts), do: opts

  def call(%Plug.Conn{request_path: "/health"} = conn, _opts) do
    conn
    |> put_resp_content_type("application/json")
    |> send_resp(200, Jason.encode!(%{status: "ok"}))
    |> halt()
  end

  def call(conn, _opts), do: conn
end
