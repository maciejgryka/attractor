defmodule Attractor.Agent.Subagent.Supervisor do
  @moduledoc "DynamicSupervisor for child session (subagent) processes."

  use DynamicSupervisor

  def start_link(init_arg) do
    DynamicSupervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    DynamicSupervisor.init(strategy: :one_for_one)
  end

  @doc "Start a child session under this supervisor."
  def start_child(opts) do
    DynamicSupervisor.start_child(__MODULE__, {Attractor.Agent.Session, opts})
  end
end
