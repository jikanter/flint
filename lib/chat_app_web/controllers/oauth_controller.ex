defmodule ChatAppWeb.OAuthController do
  use ChatAppWeb, :controller

  alias ChatApp.Accounts.OAuth

  @doc """
  Handles OAuth callback from providers (GitHub, Discord, Twitch, etc.).
  Exchanges the authorization code for tokens and stores the connected account.
  """
  def callback(conn, %{"provider" => provider, "code" => code}) do
    user = conn.assigns.current_scope.user

    case exchange_code(provider, code) do
      {:ok, account_attrs} ->
        connect_and_redirect(conn, user, provider, account_attrs)

      {:error, reason} ->
        conn
        |> put_flash(:error, "OAuth error: #{reason}")
        |> redirect(to: ~p"/profile")
    end
  end

  def callback(conn, %{"provider" => _provider, "error" => error}) do
    conn
    |> put_flash(:error, "OAuth authorization denied: #{error}")
    |> redirect(to: ~p"/profile")
  end

  defp connect_and_redirect(conn, user, provider, account_attrs) do
    case OAuth.connect_account(user.id, account_attrs) do
      {:ok, _account} ->
        conn
        |> put_flash(:info, "#{String.capitalize(provider)} account connected!")
        |> redirect(to: ~p"/profile")

      {:error, _changeset} ->
        conn
        |> put_flash(:error, "Failed to connect #{provider} account")
        |> redirect(to: ~p"/profile")
    end
  end

  # Exchange authorization code for tokens based on provider.
  # Real token exchange will be implemented per-provider when OAuth credentials are configured.
  # Returns {:ok, map} on success or {:error, reason} on failure.
  defp exchange_code(provider, code) do
    config = Application.get_env(:chat_app, :oauth_providers, %{})[String.to_atom(provider)]

    cond do
      is_nil(config) ->
        {:error, "Provider #{provider} not configured"}

      provider == "github" ->
        exchange_github_token(code, config)

      true ->
        {:error, "OAuth token exchange for #{provider} not yet implemented"}
    end
  end

  defp exchange_github_token(code, config) do
    body =
      URI.encode_query(%{
        client_id: config[:client_id],
        client_secret: config[:client_secret],
        code: code
      })

    case :httpc.request(
           :post,
           {~c"https://github.com/login/oauth/access_token", [{~c"accept", ~c"application/json"}],
            ~c"application/x-www-form-urlencoded", body},
           [],
           []
         ) do
      {:ok, {{_, 200, _}, _headers, resp_body}} ->
        case Jason.decode(to_string(resp_body)) do
          {:ok, %{"access_token" => token} = data} ->
            case fetch_github_user(token) do
              {:ok, user_info} ->
                {:ok,
                 %{
                   provider: "github",
                   provider_uid: to_string(user_info["id"]),
                   provider_username: user_info["login"],
                   access_token: token,
                   refresh_token: data["refresh_token"],
                   token_expires_at: nil
                 }}

              error ->
                error
            end

          {:ok, %{"error" => error}} ->
            {:error, error}

          _ ->
            {:error, "Failed to parse GitHub token response"}
        end

      _ ->
        {:error, "Failed to exchange GitHub authorization code"}
    end
  end

  defp fetch_github_user(token) do
    case :httpc.request(
           :get,
           {~c"https://api.github.com/user",
            [{~c"authorization", ~c"Bearer #{token}"}, {~c"user-agent", ~c"Flint"}]},
           [],
           []
         ) do
      {:ok, {{_, 200, _}, _headers, resp_body}} ->
        case Jason.decode(to_string(resp_body)) do
          {:ok, user_data} -> {:ok, user_data}
          _ -> {:error, "Failed to parse GitHub user data"}
        end

      _ ->
        {:error, "Failed to fetch GitHub user info"}
    end
  end
end
