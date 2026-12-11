defmodule Studio.Application do
  use Application

  @impl true
  def start(_type, _args) do
    children = [
      StudioWeb.Telemetry,
      Studio.Repo,
      {DNSCluster, query: Application.get_env(:studio, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: Studio.PubSub},
      Studio.ReminderScheduler,
      {Task.Supervisor, name: Studio.TaskSup},
      StudioWeb.Endpoint
    ]

    opts = [strategy: :one_for_one, name: Studio.Supervisor]
    Supervisor.start_link(children, opts)
  end

  @impl true
  def config_change(changed, _new, removed) do
    StudioWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
