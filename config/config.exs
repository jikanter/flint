# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :chat_app, :scopes,
  user: [
    default: true,
    module: ChatApp.Accounts.Scope,
    assign_key: :current_scope,
    access_path: [:user, :id],
    schema_key: :user_id,
    schema_type: :id,
    schema_table: :users,
    test_data_fixture: ChatApp.AccountsFixtures,
    test_setup_helper: :register_and_log_in_user
  ]

config :chat_app,
  ecto_repos: [ChatApp.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :chat_app, ChatAppWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: ChatAppWeb.ErrorHTML, json: ChatAppWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: ChatApp.PubSub,
  live_view: [signing_salt: "8ym8y8sc"]

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :chat_app, ChatApp.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  chat_app: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.1.12",
  chat_app: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__)
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# DOB encryption key (generate a proper 32-byte key for production)
config :chat_app, :dob_encryption_key, :crypto.strong_rand_bytes(32)

# ClamAV content scanner
config :chat_app, :clamd_host, "localhost"
config :chat_app, :clamd_port, 3310

# Configure Hammer rate limiter
config :hammer,
  backend: {Hammer.Backend.ETS, [expiry_ms: 60_000 * 60, cleanup_interval_ms: 60_000 * 10]}

# Configure Oban background jobs
config :chat_app, Oban,
  repo: ChatApp.Repo,
  queues: [default: 10, mailers: 5, media: 3, notifications: 5, webhooks: 10],
  plugins: [
    Oban.Plugins.Pruner,
    {Oban.Plugins.Cron,
     crontab: [
       {"0 9 * * *", ChatApp.Workers.DigestWorker},
       {"0 2 * * *", ChatApp.Workers.StatsAggregationWorker},
       {"* * * * *", ChatApp.Workers.PollExpiryWorker},
       {"*/5 * * * *", ChatApp.Workers.EventReminderWorker}
     ]}
  ]

# Upload adapter (:local in dev, :s3 in prod)
config :chat_app, :upload_adapter, :local

# Phone verification adapter (StubAdapter in dev, TwilioAdapter in prod)
config :chat_app, :phone_verification_adapter, ChatApp.Accounts.PhoneVerification.StubAdapter

# AI content moderation adapter (StubAdapter in dev, OpenAIAdapter in prod)
config :chat_app, :content_moderator_adapter, ChatApp.ContentModerator.StubAdapter

# Tenor GIF API key (optional - GIF picker disabled without it)
config :chat_app, :tenor_api_key, nil

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Push notifications — disabled by default, enabled via env vars in runtime.exs
config :chat_app, :push_enabled, false

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
