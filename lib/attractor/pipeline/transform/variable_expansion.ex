defmodule Attractor.Pipeline.Transform.VariableExpansion do
  @moduledoc """
  Expands $goal in node prompt attributes to the graph-level goal attribute.
  """
  @behaviour Attractor.Pipeline.Transform

  alias Attractor.Pipeline.Graph

  @impl true
  def apply(%Graph{} = graph) do
    goal = Graph.goal(graph)

    Graph.update_all_nodes(graph, fn node ->
      if String.contains?(node.prompt, "$goal") do
        %{node | prompt: String.replace(node.prompt, "$goal", goal)}
      else
        node
      end
    end)
  end
end
