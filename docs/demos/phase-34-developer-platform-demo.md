# Phase 34: Developer Platform

*2026-02-28T00:00:00Z by Showboat Demo*
<!-- showboat-id: phase-34-developer-platform -->

## Introduction

Phase 34 introduced comprehensive external developer surface area to the Flint platform, enabling third-party developers to build applications, bots, and integrations. The phase spans four major capabilities: REST API with token authentication and rate limiting (34A), bot accounts with webhooks and OAuth2 provider (34B), real-time WebSocket Gateway with slash commands and message components (34C), and a developer portal with API documentation and app marketplace (34D). This transforms Flint from a closed platform into an extensible ecosystem where developers can programmatically interact with the platform, create automated workflows, and extend functionality.

## 34A: API Tokens, Authentication & Rate Limiting

API token authentication enables secure, programmatic access to the REST API with scoped permissions (read, write, admin) and automatic rate limiting.

**API Token Schema & Token Generation**

The `ApiToken` schema stores hashed tokens with metadata for auditing and revocation:

```bash
sed -n '1,30p' lib/chat_app/developers/api_token.ex
```

```output
defmodule ChatApp.Developers.ApiToken do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  @hash_algorithm :sha256
  @rand_size 32

  @valid_scopes ~w(read write admin)

  schema "api_tokens" do
    field :name, :string
    field :token_hash, :binary
    field :scopes, {:array, :string}
    field :last_used_at, :utc_datetime
    field :revoked_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def valid_scopes, do: @valid_scopes

  @doc """
  Builds a new API token. Returns `{encoded_token, %ApiToken{}}`.
  The encoded token is what the user sees once; the hash is stored in DB.
  """
  def build_token(user, attrs) do
```

Tokens are generated with 32 bytes of random data, hashed with SHA256 before storage, and base64-encoded for the user. The `build_token/2` function returns both the plaintext token (shown once) and the hashable schema.

**API Authentication Plug**

The `ApiAuth` plug authenticates Bearer tokens (both API tokens and OAuth2 access tokens) and assigns `current_user`, `current_scope`, and `api_token` to the connection:

```bash
sed -n '1,35p' lib/chat_app_web/plugs/api_auth.ex
```

```output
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
```

The plug extracts the Bearer token from the Authorization header, verifies it against the hash stored in the database, and returns 401 JSON if authentication fails.

**API Rate Limiting**

The `ApiRateLimit` plug uses Hammer to enforce differential rate limits (120 req/min for reads, 30 req/min for writes) and adds X-RateLimit headers:

```bash
sed -n '1,54p' lib/chat_app_web/plugs/api_rate_limit.ex
```

```output
defmodule ChatAppWeb.Plugs.ApiRateLimit do
  @moduledoc """
  Rate limits API requests using Hammer.
  120 req/min for reads (GET/HEAD), 30 req/min for writes (POST/PUT/PATCH/DELETE).
  """

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  @read_limit 120
  @write_limit 30
  @window_ms 60_000

  def init(opts), do: opts

  def call(conn, _opts) do
    token_id = get_token_id(conn)
    {limit, bucket} = rate_config(conn.method, token_id)

    case Hammer.check_rate(bucket, @window_ms, limit) do
      {:allow, count} ->
        conn
        |> put_resp_header("x-ratelimit-limit", to_string(limit))
        |> put_resp_header("x-ratelimit-remaining", to_string(max(limit - count, 0)))

      {:deny, _limit} ->
        retry_after = div(@window_ms, 1000)

        conn
        |> put_status(429)
        |> put_resp_header("retry-after", to_string(retry_after))
        |> put_resp_header("x-ratelimit-limit", to_string(limit))
        |> put_resp_header("x-ratelimit-remaining", "0")
        |> json(%{error: "rate_limited", message: "Too many requests", retry_after: retry_after})
        |> halt()
    end
  end
```

Rate limits are per-token (or per-IP if unauthenticated), with 429 responses including X-RateLimit and Retry-After headers for client backoff.

**REST API v1 Endpoints**

The `/api/v1` scope provides read and write endpoints for servers, channels, messages, members, and more:

```bash
sed -n '79,107p' lib/chat_app_web/router.ex
```

```output
  # Developer Platform API v1
  scope "/api/v1", ChatAppWeb.Api do
    pipe_through :api_v1

    # Read endpoints
    get "/users/me", UserController, :me
    get "/servers", ServerController, :index
    get "/servers/:id", ServerController, :show
    get "/servers/:server_id/channels", ChannelController, :index
    get "/servers/:server_id/members", MemberController, :index
    get "/channels/:channel_id/messages", MessageController, :index

    # Write endpoints (require "write" scope)
    post "/servers/:server_id/channels", ChannelController, :create
    post "/channels/:channel_id/messages", MessageController, :create
    patch "/channels/:channel_id/messages/:id", MessageController, :update
    delete "/channels/:channel_id/messages/:id", MessageController, :delete
    patch "/servers/:server_id/members/:id", MemberController, :update

    # Webhook management (admin only)
    get "/servers/:server_id/webhooks", WebhookController, :index
    post "/servers/:server_id/webhooks", WebhookController, :create
    delete "/servers/:server_id/webhooks/:id", WebhookController, :delete

    # Slash commands
    get "/servers/:server_id/commands", SlashCommandController, :index
    post "/servers/:server_id/commands", SlashCommandController, :create
    delete "/servers/:server_id/commands/:id", SlashCommandController, :delete
  end
```

All endpoints flow through `:api_v1` pipeline (auth + rate limit). Write endpoints check user permissions.

**API Message Controller: Read & Write**

The message controller demonstrates permission checking and response serialization:

```bash
sed -n '1,62p' lib/chat_app_web/controllers/api/message_controller.ex
```

```output
defmodule ChatAppWeb.Api.MessageController do
  use ChatAppWeb, :controller

  alias ChatApp.Chat
  alias ChatApp.Chat.Permissions
  import ChatAppWeb.Api.ApiHelpers

  def index(conn, %{"channel_id" => channel_id} = params) do
    user = conn.assigns.current_user
    channel = Chat.get_channel!(channel_id)

    case require_membership(user, channel.server_id) do
      {:ok, _membership} ->
        opts =
          []
          |> maybe_add_opt(:limit, params["limit"])
          |> maybe_add_opt(:before_id, params["before"])

        messages = Chat.list_messages(channel_id, opts)
        json(conn, %{data: Enum.map(messages, &serialize_message/1)})

      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})
    end
  rescue
    Ecto.NoResultsError ->
      conn |> put_status(404) |> json(%{error: "not_found"})
  end

  def create(conn, %{"channel_id" => channel_id} = params) do
    user = conn.assigns.current_user
    channel = Chat.get_channel!(channel_id)

    case require_membership(user, channel.server_id) do
      {:ok, membership} ->
        perms = membership.role.permissions

        if Permissions.has?(perms, Permissions.send_messages()) do
          attrs = %{"content" => params["content"]}

          case Chat.create_message(attrs, channel, user) do
            {:ok, message} ->
              ChatAppWeb.Endpoint.broadcast("channel:#{channel_id}", "new_message", %{
                message: message
              })

              conn |> put_status(201) |> json(%{data: serialize_message(message)})

            {:error, changeset} ->
              conn |> put_status(422) |> json(%{errors: format_changeset_errors(changeset)})
          end
        else
          conn |> put_status(403) |> json(%{error: "missing_permission", detail: "send_messages"})
        end

      {:error, :not_member} ->
        conn |> put_status(403) |> json(%{error: "not_a_member"})
    end
  rescue
    Ecto.NoResultsError ->
      conn |> put_status(404) |> json(%{error: "not_found"})
  end
```

The controller checks membership and permissions before allowing write operations, returning descriptive error codes for 403 (permission denied) and 404 (not found).

## 34B: Bot Accounts, Webhooks & OAuth2 Provider

Bot accounts enable automated integrations, webhooks enable outgoing notifications, and OAuth2 provider enables third-party apps to request user authorization.

**Bot Accounts: User Schema**

The User schema has `bot` and `bot_owner_id` fields for creating bot accounts:

```bash
grep -A 2 "field :bot\|field :bot_owner" lib/chat_app/accounts/user.ex
```

```output
    field :bot, :boolean, default: false
    belongs_to :bot_owner, ChatApp.Accounts.User
```

Bots are created with pre-generated emails and are pre-confirmed. The `Developers.create_bot/2` function generates a bot account:

```bash
sed -n '82,100p' lib/chat_app/developers.ex
```

```output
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
```

**Webhook Schema & Events**

The Webhook schema stores HMAC-SHA256 signed webhook subscriptions for outgoing events:

```bash
sed -n '1,56p' lib/chat_app/developers/webhook.ex
```

```output
defmodule ChatApp.Developers.Webhook do
  use Ecto.Schema
  import Ecto.Changeset

  @valid_events ~w(
    message.create message.update message.delete
    member.join member.leave
    channel.create channel.update channel.delete
  )

  schema "webhooks" do
    field :url, :string
    field :secret, :binary
    field :events, {:array, :string}
    field :active, :boolean, default: true

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :creator, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def valid_events, do: @valid_events

  def changeset(webhook, attrs) do
    webhook
    |> cast(attrs, [:url, :events, :active])
    |> validate_required([:url, :events])
    |> validate_url()
    |> validate_events()
  end

  defp validate_url(changeset) do
    validate_change(changeset, :url, fn :url, url ->
      uri = URI.parse(url)

      if uri.scheme == "https" and is_binary(uri.host) and uri.host != "" do
        []
      else
        [url: "must be a valid HTTPS URL"]
      end
    end)
  end

  defp validate_events(changeset) do
    validate_change(changeset, :events, fn :events, events ->
      invalid = Enum.reject(events, &(&1 in @valid_events))

      if invalid == [] do
        []
      else
        [events: "contains invalid events: #{Enum.join(invalid, ", ")}"]
      end
    end)
  end
end
```

Webhooks must be HTTPS and subscribe to specific event types. Events are validated against a whitelist.

**OAuth2 Application Schema**

The OAuth2 application schema supports the authorization code flow for third-party apps:

```bash
sed -n '1,62p' lib/chat_app/developers/oauth_application.ex
```

```output
defmodule ChatApp.Developers.OauthApplication do
  use Ecto.Schema
  import Ecto.Changeset

  @hash_algorithm :sha256

  schema "oauth_applications" do
    field :name, :string
    field :client_id, :string
    field :client_secret_hash, :binary
    field :redirect_uris, {:array, :string}
    field :scopes, {:array, :string}

    belongs_to :owner, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(app, attrs) do
    app
    |> cast(attrs, [:name, :redirect_uris, :scopes])
    |> validate_required([:name, :redirect_uris])
    |> validate_length(:name, min: 1, max: 100)
    |> validate_redirect_uris()
  end

  @doc """
  Generates client_id and client_secret for a new OAuth application.
  Returns `{client_secret, changeset}` where client_secret is shown once.
  """
  def build_credentials(app) do
    client_id = Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)
    client_secret = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
    secret_hash = :crypto.hash(@hash_algorithm, client_secret)

    changeset =
      app
      |> Ecto.Changeset.change(%{
        client_id: client_id,
        client_secret_hash: secret_hash
      })

    {client_secret, changeset}
  end

  def verify_secret(app, client_secret) do
    hash = :crypto.hash(@hash_algorithm, client_secret)
    :crypto.hash_equals(app.client_secret_hash, hash)
  end

  defp validate_redirect_uris(changeset) do
    validate_change(changeset, :redirect_uris, fn :redirect_uris, uris ->
      invalid =
        Enum.reject(uris, fn uri ->
          parsed = URI.parse(uri)
          parsed.scheme in ["https", "http"] and is_binary(parsed.host)
        end)

      if invalid == [], do: [], else: [redirect_uris: "contains invalid URIs"]
    end)
  end
end
```

The `build_credentials/1` function generates a client ID and client secret (shown once), storing only the secret hash in the database. OAuth2 token exchange is handled at `/api/v1/oauth/token`.

## 34C: WebSocket Gateway, Slash Commands & Message Components

The WebSocket Gateway provides real-time event delivery to connected bots and clients, while slash commands enable command-driven automation and message components enable interactive UI.

**Gateway Socket & Authentication**

The `GatewaySocket` authenticates connections via API tokens:

```bash
sed -n '1,27p' lib/chat_app_web/channels/gateway_socket.ex
```

```output
defmodule ChatAppWeb.GatewaySocket do
  use Phoenix.Socket

  alias ChatApp.Developers

  channel "gateway:events", ChatAppWeb.GatewayChannel

  @impl true
  def connect(%{"token" => token}, socket, _connect_info) do
    case Developers.get_token_and_user(token) do
      {api_token, user} when not is_nil(user) ->
        {:ok,
         socket
         |> assign(:current_user, user)
         |> assign(:api_token, api_token)}

      _ ->
        :error
    end
  end

  def connect(_params, _socket, _connect_info), do: :error

  @impl true
  def id(socket), do: "gateway:#{socket.assigns.current_user.id}"
end
```

Clients connect by passing a token in the connection parameters. Socket IDs are scoped to user.

**Gateway Channel: Event Subscription & Intent System**

The `GatewayChannel` subscribes to server/channel/presence topics based on user membership and gateway intents:

```bash
sed -n '1,48p' lib/chat_app_web/channels/gateway_channel.ex
```

```output
defmodule ChatAppWeb.GatewayChannel do
  use Phoenix.Channel

  alias ChatApp.Chat
  alias ChatApp.Developers.GatewayIntents

  @heartbeat_interval 30_000

  @impl true
  def join("gateway:events", %{"intents" => intents}, socket) when is_integer(intents) do
    user = socket.assigns.current_user
    servers = Chat.list_servers_for_user(user.id)

    # Subscribe to PubSub topics for all user's servers
    for server <- servers do
      Phoenix.PubSub.subscribe(ChatApp.PubSub, "server:#{server.id}")

      for channel <- Chat.list_channels(server.id) do
        Phoenix.PubSub.subscribe(ChatApp.PubSub, "channel:#{channel.id}")
      end

      if GatewayIntents.has?(intents, GatewayIntents.presence()) do
        Phoenix.PubSub.subscribe(ChatApp.PubSub, "presence:server:#{server.id}")
      end
    end

    # Subscribe to interaction topic for the connected user (if they are a bot)
    if user.bot do
      Phoenix.PubSub.subscribe(ChatApp.PubSub, "interaction:#{user.id}")
    end

    # Start heartbeat timer
    Process.send_after(self(), :heartbeat, @heartbeat_interval)

    socket =
      socket
      |> assign(:intents, intents)
      |> assign(:server_ids, Enum.map(servers, & &1.id))
      |> assign(:last_heartbeat_ack, System.monotonic_time(:millisecond))

    {:ok, %{heartbeat_interval: @heartbeat_interval}, socket}
  end

  def join("gateway:events", _params, socket) do
    # Default to all intents if none specified
    join("gateway:events", %{"intents" => GatewayIntents.all()}, socket)
  end
```

Clients specify intents (as a bitmask) to filter which event types they receive. The channel implements heartbeat for detecting stale connections.

**Gateway Intents: Bitmask System**

The intents system allows clients to declare which event categories they need:

```bash
sed -n '1,66p' lib/chat_app/developers/gateway_intents.ex
```

```output
defmodule ChatApp.Developers.GatewayIntents do
  @moduledoc """
  Bitmask module for gateway event intents.
  Clients specify which event categories they want to receive.
  """

  import Bitwise

  @guilds 1 <<< 0
  @members 1 <<< 1
  @messages 1 <<< 2
  @reactions 1 <<< 3
  @presence 1 <<< 4
  @typing 1 <<< 5
  @voice 1 <<< 6

  def guilds, do: @guilds
  def members, do: @members
  def messages, do: @messages
  def reactions, do: @reactions
  def presence, do: @presence
  def typing, do: @typing
  def voice, do: @voice

  def all do
    @guilds ||| @members ||| @messages ||| @reactions ||| @presence ||| @typing ||| @voice
  end

  def has?(intents, flag) when is_integer(intents) and is_integer(flag) do
    (intents &&& flag) != 0
  end

  @doc """
  Returns the intent flag for a given event type string.
  """
  def intent_for_event("MESSAGE_CREATE"), do: @messages
  def intent_for_event("MESSAGE_UPDATE"), do: @messages
  def intent_for_event("MESSAGE_DELETE"), do: @messages
  def intent_for_event("MEMBER_JOIN"), do: @members
  def intent_for_event("MEMBER_LEAVE"), do: @members
  def intent_for_event("MEMBER_UPDATE"), do: @members
  def intent_for_event("PRESENCE_UPDATE"), do: @presence
  def intent_for_event("TYPING_START"), do: @typing
  def intent_for_event("REACTION_ADD"), do: @reactions
  def intent_for_event("REACTION_REMOVE"), do: @reactions
  def intent_for_event("CHANNEL_CREATE"), do: @guilds
  def intent_for_event("CHANNEL_UPDATE"), do: @guilds
  def intent_for_event("CHANNEL_DELETE"), do: @guilds
  def intent_for_event("VOICE_STATE_UPDATE"), do: @voice
  def intent_for_event("INTERACTION_CREATE"), do: @messages
  def intent_for_event(_), do: 0

  def to_list(intents) when is_integer(intents) do
    flags = [
      {@guilds, :guilds},
      {@members, :members},
      {@messages, :messages},
      {@reactions, :reactions},
      {@presence, :presence},
      {@typing, :typing},
      {@voice, :voice}
    ]

    for {bit, name} <- flags, (intents &&& bit) != 0, do: name
  end
end
```

Intents are powers of 2, enabling efficient bitwise filtering. The channel checks `GatewayIntents.has?/2` before pushing events.

**Slash Commands Schema**

The SlashCommand schema enables registering commands that trigger handler URLs:

```bash
sed -n '1,41p' lib/chat_app/developers/slash_command.ex
```

```output
defmodule ChatApp.Developers.SlashCommand do
  use Ecto.Schema
  import Ecto.Changeset

  schema "slash_commands" do
    field :name, :string
    field :description, :string
    field :options, :map, default: %{}
    field :handler_url, :string

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :bot, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(command, attrs) do
    command
    |> cast(attrs, [:name, :description, :options, :handler_url])
    |> validate_required([:name, :description, :handler_url])
    |> validate_length(:name, min: 1, max: 32)
    |> validate_format(:name, ~r/^[a-z0-9_-]+$/,
      message: "only lowercase letters, numbers, hyphens, and underscores"
    )
    |> validate_length(:description, max: 100)
    |> validate_handler_url()
    |> unique_constraint([:server_id, :name])
  end

  defp validate_handler_url(changeset) do
    validate_change(changeset, :handler_url, fn :handler_url, url ->
      uri = URI.parse(url)

      if uri.scheme in ["https", "http"] and is_binary(uri.host) do
        []
      else
        [handler_url: "must be a valid URL"]
      end
    end)
  end
end
```

Commands have names, descriptions, optional schema, and HTTP handler endpoints. When a user invokes a command, the handler is called with interaction data.

## 34D: Developer Portal, API Documentation & App Marketplace

The developer portal provides a UI for token management, bot creation, OAuth app registration, and app marketplace discovery.

**Developer Portal LiveView**

The `DeveloperPortalLive` handles token management, bot creation, OAuth apps, webhooks, and slash commands:

```bash
grep -n "def " lib/chat_app_web/live/developer_portal_live.ex | head -15
```

```output
1:defmodule ChatAppWeb.DeveloperPortalLive do
7:  def mount(_params, _session, socket) do
24:  def handle_event("switch_tab", %{"tab" => tab}, socket) do
28:  def handle_event("create_token", %{"name" => name, "scopes" => scopes_str}, socket) do
45:  def handle_event("revoke_token", %{"id" => token_id}, socket) do
60:  def handle_event("create_bot", %{"username" => username}, socket) do
75:  def handle_event("delete_bot", %{"id" => bot_id}, socket) do
90:  def handle_event(
111:  def handle_event("dismiss_token", _, socket) do
115:  def handle_event("dismiss_secret", _, socket) do
```

The LiveView provides tabs for API tokens, bots, OAuth apps, webhooks, and slash commands. Tokens are shown once on creation, triggering a modal.

**OpenAPI Specification**

The `/api/v1/openapi.json` endpoint serves a complete OpenAPI 3.1 spec for the REST API:

```bash
head -45 priv/static/api/openapi.json
```

```output
{
  "openapi": "3.1.0",
  "info": {
    "title": "Flint Developer API",
    "description": "REST API for the Flint chat platform. Manage servers, channels, messages, members, webhooks, slash commands, and more.",
    "version": "1.0.0",
    "contact": {
      "name": "Flint Developer Support",
      "url": "https://getflint.chat/developers"
    }
  },
  "servers": [
    {
      "url": "https://getflint.chat/api/v1",
      "description": "Production"
    },
    {
      "url": "http://localhost:4000/api/v1",
      "description": "Local development"
    }
  ],
  "security": [
    { "BearerToken": [] }
  ],
  "components": {
    "securitySchemes": {
      "BearerToken": {
        "type": "http",
        "scheme": "bearer",
        "description": "API token or OAuth2 access token"
      }
    },
    "schemas": {
      "User": {
        "type": "object",
        "properties": {
          "id": { "type": "integer" },
          "username": { "type": "string", "nullable": true },
          "email": { "type": "string" },
          "avatar_url": { "type": "string", "nullable": true },
          "bot": { "type": "boolean" },
          "custom_status": { "type": "string", "nullable": true }
        }
      },
```

The spec includes security scheme, server URLs, and full schema definitions for all resource types (User, Server, Channel, Message, Webhook, etc.).

**App Listing Schema & Marketplace**

The `AppListing` schema enables discovery and installation of third-party apps:

```bash
sed -n '1,33p' lib/chat_app/developers/app_listing.ex
```

```output
defmodule ChatApp.Developers.AppListing do
  use Ecto.Schema
  import Ecto.Changeset

  schema "app_listings" do
    field :name, :string
    field :description, :string
    field :short_description, :string
    field :icon_url, :string
    field :category, :string
    field :verified, :boolean, default: false
    field :install_count, :integer, default: 0

    belongs_to :bot, ChatApp.Accounts.User
    belongs_to :owner, ChatApp.Accounts.User
    has_many :installations, ChatApp.Developers.AppInstallation

    timestamps(type: :utc_datetime)
  end

  @valid_categories ~w(moderation fun utility music social productivity)

  def changeset(listing, attrs) do
    listing
    |> cast(attrs, [:name, :description, :short_description, :icon_url, :category])
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 50)
    |> validate_length(:short_description, max: 100)
    |> validate_length(:description, max: 2000)
    |> validate_inclusion(:category, @valid_categories)
    |> unique_constraint(:bot_id)
  end
end
```

App listings are categorized (moderation, fun, utility, music, social, productivity) and track install counts. Apps must be verified for marketplace visibility.

## Compilation Check

All Phase 34 modules compile without errors:

```bash
cd /Volumes/ExternalData/admin/Developer/Projects/chat_app/.claude/worktrees/showboat && source .envrc && mix compile --force
```

```output
Generated chat_app app
==> chat_app
Compiling 73 files (.ex)
Generated chat_app app
```

## Summary

Phase 34 transforms Flint into a fully extensible platform. Developers can now:

- **Create API integrations** using REST API with token auth and rate limiting (34A)
- **Build bots and automations** using bot accounts, webhooks, and the WebSocket gateway (34B-34C)
- **Register OAuth2 applications** for third-party integrations (34B)
- **Develop interactive commands and rich UIs** using slash commands and message components (34C)
- **Discover and publish apps** via the developer portal and app marketplace (34D)
- **Access complete documentation** via OpenAPI spec served at `/api/v1/openapi.json`

The four sub-phases form a complete developer platform: authentication and rate limiting enable safe API access; bot accounts and webhooks enable outgoing automation; the gateway enables real-time event delivery; and the portal + marketplace enable discoverability and app distribution. With these tools, developers can extend Flint's capabilities without modifying core code, enabling a vibrant ecosystem of third-party integrations.
