defmodule Attractor.Pipeline.Handler.StartHandler do
  @moduledoc "No-op handler for pipeline entry point."
  @behaviour Attractor.Pipeline.Handler

  alias Attractor.Pipeline.State.Outcome

  @impl true
  def execute(_node, context, _graph, _logs_root) do
    {Outcome.success(), context}
  end
end
