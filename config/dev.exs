import Config

config :studio, Studio.Repo,
  username: System.get_env("PGUSER") || "postgres",
  password: System.get_env("PGPASSWORD") || "postgres",
  hostname: System.get_env("PGHOST") || "localhost",
  port: String.to_integer(System.get_env("PGPORT") || "5432"),
  database: "studio_dev",
  stacktrace: true,
  show_sensitive_data_on_connection_error: true,
  pool_size: 10

config :studio, StudioWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}],
  check_origin: false,
  code_reloader: true,
  debug_errors: true,
  secret_key_base: "Mqveu7BgptzoF1jDz2jRHe6C2UGG9rXMt1yci0wZwKqwj1hFyiqHOZcjjk4zuR0r",
  watchers: [
    esbuild: {Esbuild, :install_and_run, [:studio, ~w(--sourcemap=inline --watch)]},
    tailwind: {Tailwind, :install_and_run, [:studio, ~w(--watch)]}
  ]

config :studio, dev_routes: true

config :logger, :default_formatter, format: "[$level] $message\n"

config :phoenix, :stacktrace_depth, 20

config :phoenix, :plug_init_mode, :runtime

config :phoenix_live_view,
  debug_heex_annotations: true,
  debug_attributes: true,
  enable_expensive_runtime_checks: true

config :swoosh, :api_client, false
