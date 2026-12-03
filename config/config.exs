# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

# Beta Sigma, the group's staff system. Each person connects their own account
# by pasting a personal API token (created in Beta Sigma's settings) into their
# SLA settings; see Sla.BetaSigma.
config :sla, :beta_sigma, base_url: "https://betasigmacorporation.com"

config :sla, :scopes,
  user: [
    default: true,
    module: Sla.Accounts.Scope,
    assign_key: :current_scope,
    access_path: [:user, :id],
    schema_key: :user_id,
    schema_type: :id,
    schema_table: :users,
    test_data_fixture: Sla.AccountsFixtures,
    test_setup_helper: :register_and_log_in_user
  ]

config :sla,
  ecto_repos: [Sla.Repo],
  generators: [timestamp_type: :utc_datetime],
  storage: [adapter: Sla.Storage.Local, root: "priv/storage"]

config :sla, Oban,
  repo: Sla.Repo,
  queues: [default: 10, reminders: 5, mailers: 5, pdf: 2, ai: 2, ocr: 2],
  plugins: [
    {Oban.Plugins.Cron,
     crontab: [
       {"0 5 * * *", Sla.Tracker.Workers.DailyDigest},
       {"*/15 * * * *", Sla.Tracker.Workers.DueReminder},
       {"30 5 * * *", Sla.Tracker.Workers.Escalation},
       {"0 6 * * *", Sla.Tracker.Workers.DormantMatter}
     ]}
  ]

config :sla, :tracker, escalation_days: 3, dormant_days: [30, 60, 90]

config :sla, Sla.AI,
  provider: Sla.AI.Claude,
  model: "claude-sonnet-4-5",
  retries: 2,
  timeout: 30_000

# Configure the endpoint
config :sla, SlaWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: SlaWeb.ErrorHTML, json: SlaWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Sla.PubSub,
  live_view: [signing_salt: "Kzqe81DO"]

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure the mailer
#
# By default it uses the "Local" adapter which stores the emails
# locally. You can see the emails in your browser, at "/dev/mailbox".
#
# For production it's recommended to configure a different adapter
# at the `config/runtime.exs`.
config :sla, Sla.Mailer, adapter: Swoosh.Adapters.Local

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  sla: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.0",
  sla: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
