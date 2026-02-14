defmodule Attractor.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      # LLM Client
      {Registry, keys: :unique, name: Attractor.LLM.ClientRegistry},
      Attractor.LLM.DefaultClient,

      # Agent infrastructure
      {Phoenix.PubSub, name: Attractor.PubSub},
      {Registry, keys: :unique, name: Attractor.Agent.SessionRegistry},
      {DynamicSupervisor, name: Attractor.Agent.SessionSupervisor, strategy: :one_for_one},

      # Pipeline infrastructure
      {Registry, keys: :duplicate, name: Attractor.Pipeline.EventRegistry},
      {DynamicSupervisor, name: Attractor.Pipeline.EngineSupervisor, strategy: :one_for_one},
      {Task.Supervisor, name: Attractor.Pipeline.TaskSupervisor}
    ]

    opts = [strategy: :one_for_one, name: Attractor.Supervisor]
    Supervisor.start_link(children, opts)
  end
end
