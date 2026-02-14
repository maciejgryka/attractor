defmodule Attractor.Pipeline.Handler.ConditionalHandler do
  @moduledoc """
  No-op handler for conditional routing points (diamond shape).
  The actual routing is handled by the engine's edge selection algorithm.
  """
  @behaviour Attractor.Pipeline.Handler

  alias Attractor.Pipeline.State.Outcome

  @impl true
  def execute(node, context, _graph, _logs_root) do
    {Outcome.success(notes: "Conditional node evaluated: #{node.id}"), context}
  end
end
