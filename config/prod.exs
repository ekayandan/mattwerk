import Config

config :studio, StudioWeb.Endpoint, cache_static_manifest: "priv/static/cache_manifest.json"

config :studio, StudioWeb.Endpoint,
  force_ssl: [
    rewrite_on: [:x_forwarded_proto],
    exclude: [
      hosts: ["localhost", "127.0.0.1"]
    ]
  ]

config :swoosh, api_client: Swoosh.ApiClient.Req

config :swoosh, local: false

config :logger, level: :info
