import Config

# Only in tests, remove the complexity from the password hashing algorithm
config :bcrypt_elixir, :log_rounds, 1

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :sla, Sla.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "sla_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :sla, SlaWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "XB+0xaiRecc6jaQydkniTV/PZi5xsA0Us7HMVacFnB1RqHnbOKqz1KHVGVl2Z7NZ",
  server: false

# In test we don't send emails
config :sla, Sla.Mailer, adapter: Swoosh.Adapters.Test
config :sla, Oban, testing: :manual, queues: false, plugins: false

config :sla, :storage,
  adapter: Sla.Storage.Local,
  root: Path.join(System.tmp_dir!(), "sla-test-storage")

config :sla, :beta_sigma,
  base_url: "http://beta-sigma.test",
  req_options: [plug: {Req.Test, Sla.BetaSigma}]

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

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
