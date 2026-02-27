defmodule ChatApp.Developers do
  @moduledoc """
  The Developers context manages API tokens, bots, webhooks, OAuth applications,
  and other developer platform features.
  """

  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Developers.ApiToken

  ## API Tokens

  @doc """
  Creates an API token for the given user.
  Returns `{:ok, encoded_token, api_token}` or `{:error, changeset}`.
  """
  def create_api_token(user, attrs) do
    {encoded_token, token_struct} = ApiToken.build_token(user, attrs)

    changeset = ApiToken.changeset(token_struct, attrs)

    case Repo.insert(changeset) do
      {:ok, api_token} -> {:ok, encoded_token, api_token}
      {:error, changeset} -> {:error, changeset}
    end
  end

  @doc """
  Lists all non-revoked API tokens for a user.
  """
  def list_api_tokens(user) do
    from(t in ApiToken,
      where: t.user_id == ^user.id and is_nil(t.revoked_at),
      order_by: [desc: :inserted_at]
    )
    |> Repo.all()
  end

  @doc """
  Revokes an API token. Only the owning user can revoke their tokens.
  """
  def revoke_api_token(user, token_id) do
    token =
      Repo.one(
        from t in ApiToken,
          where: t.id == ^token_id and t.user_id == ^user.id and is_nil(t.revoked_at)
      )

    case token do
      nil ->
        {:error, :not_found}

      token ->
        token
        |> Ecto.Changeset.change(%{revoked_at: DateTime.utc_now(:second)})
        |> Repo.update()
    end
  end

  @doc """
  Verifies a Bearer token and returns `{api_token, user}` or `nil`.
  Asynchronously touches `last_used_at`.
  """
  def get_token_and_user(encoded_token) do
    with {:ok, query} <- ApiToken.verify_token_query(encoded_token),
         %ApiToken{} = api_token <- Repo.one(query) do
      # Async touch last_used_at to avoid slowing down the request
      Task.start(fn ->
        Repo.update_all(ApiToken.touch_last_used_query(api_token.id), [])
      end)

      {api_token, api_token.user}
    else
      _ -> nil
    end
  end

  ## Bot Accounts

  alias ChatApp.Accounts.User

  @doc """
  Creates a bot account owned by the given user.
  Bots get a generated email and are pre-confirmed.
  """
  def create_bot(owner, attrs) do
    bot_email = "bot+#{System.unique_integer([:positive])}@bot.flint.local"

    %User{}
    |> User.bot_changeset(
      Map.merge(attrs, %{
        "bot" => true,
        "bot_owner_id" => owner.id,
        "email" => bot_email
      })
    )
    |> Ecto.Changeset.put_change(:confirmed_at, DateTime.utc_now(:second))
    |> Ecto.Changeset.put_change(:onboarding_completed, true)
    |> Repo.insert()
  end

  @doc """
  Lists all bots owned by the given user.
  """
  def list_bots(owner) do
    from(u in User,
      where: u.bot == true and u.bot_owner_id == ^owner.id,
      order_by: [desc: :inserted_at]
    )
    |> Repo.all()
  end

  @doc """
  Deletes a bot account. Only the owner can delete their bots.
  """
  def delete_bot(owner, bot_id) do
    case Repo.one(
           from(u in User,
             where: u.id == ^bot_id and u.bot == true and u.bot_owner_id == ^owner.id
           )
         ) do
      nil -> {:error, :not_found}
      bot -> Repo.delete(bot)
    end
  end

  ## Webhooks

  alias ChatApp.Developers.Webhook
  alias ChatApp.Workers.WebhookDeliveryWorker

  @doc """
  Creates a webhook for a server.
  """
  def create_webhook(creator, server_id, attrs) do
    secret = :crypto.strong_rand_bytes(32)

    %Webhook{server_id: String.to_integer("#{server_id}"), creator_id: creator.id, secret: secret}
    |> Webhook.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Lists all webhooks for a server.
  """
  def list_webhooks(server_id) do
    from(w in Webhook,
      where: w.server_id == ^server_id,
      order_by: [desc: :inserted_at]
    )
    |> Repo.all()
  end

  @doc """
  Deletes a webhook by ID, scoped to a server.
  """
  def delete_webhook(server_id, webhook_id) do
    case Repo.one(
           from(w in Webhook,
             where: w.id == ^webhook_id and w.server_id == ^server_id
           )
         ) do
      nil -> {:error, :not_found}
      webhook -> Repo.delete(webhook)
    end
  end

  @doc """
  Dispatches a webhook event to all matching active webhooks for a server.
  Enqueues Oban jobs for async delivery.
  """
  def dispatch_event(server_id, event, payload) do
    webhooks =
      from(w in Webhook,
        where: w.server_id == ^server_id and w.active == true and ^event in w.events
      )
      |> Repo.all()

    for webhook <- webhooks do
      %{webhook_id: webhook.id, event: event, payload: payload}
      |> WebhookDeliveryWorker.new()
      |> Oban.insert()
    end

    :ok
  end

  ## OAuth2

  alias ChatApp.Developers.OauthApplication
  alias ChatApp.Developers.OauthAuthorizationCode
  alias ChatApp.Developers.OauthAccessToken

  @doc """
  Creates a new OAuth application for the given user.
  Returns `{:ok, client_secret, application}` or `{:error, changeset}`.
  """
  def create_oauth_application(owner, attrs) do
    {client_secret, credentials_changeset} =
      %OauthApplication{owner_id: owner.id}
      |> OauthApplication.changeset(attrs)
      |> then(&OauthApplication.build_credentials(&1))

    case Repo.insert(credentials_changeset) do
      {:ok, app} -> {:ok, client_secret, app}
      {:error, changeset} -> {:error, changeset}
    end
  end

  def list_oauth_applications(owner) do
    from(a in OauthApplication,
      where: a.owner_id == ^owner.id,
      order_by: [desc: :inserted_at]
    )
    |> Repo.all()
  end

  def get_oauth_application_by_client_id(nil), do: nil

  def get_oauth_application_by_client_id(client_id) do
    Repo.get_by(OauthApplication, client_id: client_id)
  end

  @doc """
  Creates an authorization code for the OAuth flow.
  Returns `{:ok, encoded_code}`.
  """
  def create_authorization_code(user, application, scopes, redirect_uri) do
    {encoded_code, code_struct} =
      OauthAuthorizationCode.build_code(user, application, scopes, redirect_uri)

    case Repo.insert(code_struct) do
      {:ok, _} -> {:ok, encoded_code}
      {:error, changeset} -> {:error, changeset}
    end
  end

  @doc """
  Exchanges an authorization code for an access token.
  Returns `{:ok, encoded_token, expires_in}` or `{:error, reason}`.
  """
  def exchange_code_for_token(client_id, client_secret, code, redirect_uri) do
    with app when not is_nil(app) <- get_oauth_application_by_client_id(client_id),
         true <- OauthApplication.verify_secret(app, client_secret),
         {:ok, query} <- OauthAuthorizationCode.verify_code_query(code),
         %OauthAuthorizationCode{} = auth_code <- Repo.one(query),
         true <- auth_code.application_id == app.id,
         true <- auth_code.redirect_uri == redirect_uri do
      # Mark code as used
      auth_code
      |> Ecto.Changeset.change(%{used_at: DateTime.utc_now(:second)})
      |> Repo.update!()

      # Create access token
      {encoded_token, token_struct} =
        OauthAccessToken.build_token(auth_code.user, app, auth_code.scopes)

      case Repo.insert(token_struct) do
        {:ok, _token} -> {:ok, encoded_token, 3600}
        {:error, _} -> {:error, :token_creation_failed}
      end
    else
      _ -> {:error, :invalid_grant}
    end
  end

  @doc """
  Verifies an OAuth2 access token and returns `{:ok, %{user: user, scopes: scopes}}` or `:error`.
  """
  def verify_access_token(encoded_token) do
    with {:ok, query} <- OauthAccessToken.verify_token_query(encoded_token),
         %OauthAccessToken{} = token <- Repo.one(query) do
      {:ok, %{user: token.user, scopes: token.scopes}}
    else
      _ -> :error
    end
  end

  ## Slash Commands

  alias ChatApp.Developers.SlashCommand

  def list_slash_commands(server_id) do
    from(c in SlashCommand,
      where: c.server_id == ^server_id,
      order_by: [asc: :name]
    )
    |> Repo.all()
  end

  @doc """
  Creates a slash command. The user must own the bot specified by bot_id.
  """
  def create_slash_command(user, server_id, attrs) do
    bot_id = attrs["bot_id"] || attrs[:bot_id]

    # Verify the user owns this bot
    case Repo.one(
           from(u in User,
             where: u.id == ^bot_id and u.bot == true and u.bot_owner_id == ^user.id
           )
         ) do
      nil ->
        {:error, :not_bot_owner}

      _bot ->
        %SlashCommand{server_id: String.to_integer("#{server_id}"), bot_id: bot_id}
        |> SlashCommand.changeset(attrs)
        |> Repo.insert()
    end
  end

  def delete_slash_command(user, server_id, command_id) do
    case Repo.one(
           from(c in SlashCommand,
             where: c.id == ^command_id and c.server_id == ^server_id,
             preload: [:bot]
           )
         ) do
      nil ->
        {:error, :not_found}

      command ->
        if command.bot.bot_owner_id == user.id do
          Repo.delete(command)
        else
          {:error, :not_bot_owner}
        end
    end
  end

  ## App Directory

  alias ChatApp.Developers.AppListing
  alias ChatApp.Developers.AppInstallation

  def list_app_listings(opts \\ []) do
    search = Keyword.get(opts, :search, "")
    category = Keyword.get(opts, :category)

    query = from(a in AppListing, order_by: [desc: :install_count])

    query =
      if search && search != "" do
        search_term = "%#{search}%"
        from(a in query, where: ilike(a.name, ^search_term) or ilike(a.description, ^search_term))
      else
        query
      end

    query =
      if category do
        from(a in query, where: a.category == ^category)
      else
        query
      end

    Repo.all(query)
  end

  def create_app_listing(owner, bot_id, attrs) do
    %AppListing{owner_id: owner.id, bot_id: bot_id}
    |> AppListing.changeset(attrs)
    |> Repo.insert()
  end

  def install_app(app_listing_id, server_id, installed_by_id) do
    %AppInstallation{
      app_listing_id: app_listing_id,
      server_id: server_id,
      installed_by_id: installed_by_id
    }
    |> AppInstallation.changeset(%{})
    |> Repo.insert()
    |> case do
      {:ok, installation} ->
        # Increment install count
        from(a in AppListing, where: a.id == ^app_listing_id)
        |> Repo.update_all(inc: [install_count: 1])

        {:ok, installation}

      error ->
        error
    end
  end
end
