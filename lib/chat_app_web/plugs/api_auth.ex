defmodule ChatAppWeb.Plugs.ApiAuth do
  @moduledoc """
  Authenticates API requests via Bearer token (API tokens or OAuth2 access tokens).
  Assigns `current_user`, `current_scope`, and `api_token` on success.
  Returns 401 JSON on failure.
  """

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  alias ChatApp.Accounts.Scope
  alias ChatApp.Developers

  def init(opts), do: opts

  def call(conn, _opts) do
    with {:ok, encoded_token} <- extract_bearer_token(conn),
         {api_token, user} when not is_nil(user) <- Developers.get_token_and_user(encoded_token) do
      conn
      |> assign(:current_user, user)
      |> assign(:current_scope, Scope.for_user(user))
      |> assign(:api_token, api_token)
    else
      _ ->
        # Try OAuth2 access token as fallback
        case extract_bearer_token(conn) do
          {:ok, encoded_token} ->
            try_oauth_token(conn, encoded_token)

          _ ->
            unauthorized(conn)
        end
    end
  end

  defp extract_bearer_token(conn) do
    case get_req_header(conn, "authorization") do
      ["Bearer " <> token] -> {:ok, String.trim(token)}
      _ -> :error
    end
  end

  defp try_oauth_token(conn, encoded_token) do
    case Developers.verify_access_token(encoded_token) do
      {:ok, %{user: user, scopes: scopes}} ->
        conn
        |> assign(:current_user, user)
        |> assign(:current_scope, Scope.for_user(user))
        |> assign(:api_token, %{scopes: scopes, id: nil})

      _ ->
        unauthorized(conn)
    end
  end

  defp unauthorized(conn) do
    conn
    |> put_status(401)
    |> json(%{error: "invalid_token", message: "Missing or invalid API token"})
    |> halt()
  end
end
