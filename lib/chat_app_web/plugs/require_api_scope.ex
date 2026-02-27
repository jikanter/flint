defmodule ChatAppWeb.Plugs.RequireApiScope do
  @moduledoc """
  Plug that checks if the current API token has the required scope.
  Returns 403 if the scope is missing.

  Usage in router:
      plug RequireApiScope, scope: "write"
  """

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  def init(opts), do: opts

  def call(conn, opts) do
    required_scope = Keyword.fetch!(opts, :scope)

    case conn.assigns[:api_token] do
      %{scopes: scopes} when is_list(scopes) ->
        if required_scope in scopes or "admin" in scopes do
          conn
        else
          forbidden(conn, required_scope)
        end

      _ ->
        forbidden(conn, required_scope)
    end
  end

  defp forbidden(conn, scope) do
    conn
    |> put_status(403)
    |> json(%{error: "insufficient_scope", message: "Token requires '#{scope}' scope"})
    |> halt()
  end
end
