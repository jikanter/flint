defmodule ChatAppWeb.Api.OauthTokenController do
  use ChatAppWeb, :controller

  alias ChatApp.Developers

  def create(conn, params) do
    grant_type = params["grant_type"]
    client_id = params["client_id"]
    client_secret = params["client_secret"]
    code = params["code"]
    redirect_uri = params["redirect_uri"]

    case grant_type do
      "authorization_code" ->
        case Developers.exchange_code_for_token(client_id, client_secret, code, redirect_uri) do
          {:ok, access_token, expires_in} ->
            json(conn, %{
              access_token: access_token,
              token_type: "Bearer",
              expires_in: expires_in,
              scope: Enum.join([], " ")
            })

          {:error, reason} ->
            conn
            |> put_status(400)
            |> json(%{error: "invalid_grant", error_description: to_string(reason)})
        end

      _ ->
        conn
        |> put_status(400)
        |> json(%{error: "unsupported_grant_type"})
    end
  end
end
