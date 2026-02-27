defmodule ChatAppWeb.Api.OpenApiController do
  use ChatAppWeb, :controller

  @spec_path Application.app_dir(:chat_app, "priv/static/api/openapi.json")

  def show(conn, _params) do
    spec_path =
      if File.exists?(@spec_path) do
        @spec_path
      else
        Path.join([Application.app_dir(:chat_app), "..", "..", "priv/static/api/openapi.json"])
        |> Path.expand()
      end

    case File.read(spec_path) do
      {:ok, content} ->
        conn
        |> put_resp_content_type("application/json")
        |> send_resp(200, content)

      {:error, _} ->
        conn
        |> put_status(404)
        |> json(%{error: "OpenAPI spec not found"})
    end
  end
end
