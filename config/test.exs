import Config

# Only in tests, remove the complexity from the password hashing algorithm
config :bcrypt_elixir, :log_rounds, 1

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :chat_app, ChatApp.Repo,
  username: System.get_env("PGSQL_USERNAME", "postgres"),
  password: System.get_env("PGSQL_PASSWORD", "postgres"),
  hostname: System.get_env("PGSQL_HOST", "localhost"),
  port: String.to_integer(System.get_env("PGSQL_PORT", "5432")),
  database:
    System.get_env("PGSQL_DB", "chatapp") <> "_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :chat_app, ChatAppWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "xhYYX94zIPNeeiL9nk354non2qbdJDrxgjm8OYxfWMH/YIuuC8jvJNXtBv8ElypI",
  server: false

# In test we don't send emails
config :chat_app, ChatApp.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Inline Oban jobs in tests for synchronous execution
config :chat_app, Oban, testing: :inline

# Disable push notifications in test
config :chat_app, :push_enabled, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true
