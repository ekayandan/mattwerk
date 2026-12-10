import Config

config :studio,
  ecto_repos: [Studio.Repo],
  generators: [timestamp_type: :utc_datetime]

config :elixir, :time_zone_database, Tz.TimeZoneDatabase

config :studio, :tz, "Europe/Berlin"
config :studio, :name, "Studio Linde"
config :studio, :mail_from, {"Studio Linde", "hello@studiolinde.example"}
config :studio, :days_ahead, 14
config :studio, :late_hours, 3
config :studio, :strikes, 3
config :studio, :strike_days, 28
config :studio, :block_days, 7
config :studio, :notifiers, [Studio.Notifier.Email]
config :studio, :waitlist_strategy, Studio.Waitlist.Strategy.Everyone

config :studio, StudioWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: StudioWeb.ErrorHTML, json: StudioWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Studio.PubSub,
  live_view: [signing_salt: "mxBy2Oox"]

config :phoenix_live_view,
  root_tag_attribute: "phx-r"

config :studio, Studio.Mailer, adapter: Swoosh.Adapters.Local

config :esbuild,
  version: "0.25.4",
  studio: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

config :tailwind,
  version: "4.3.0",
  studio: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

config :phoenix, :json_library, Jason

import_config "#{config_env()}.exs"
