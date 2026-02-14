defmodule Attractor.Pipeline.Validation.Rules.TerminalNode do
  @behaviour Attractor.Pipeline.Validation.LintRule

  alias Attractor.Pipeline.Validation.Diagnostic

  @impl true
  def name, do: "terminal_node"

  @impl true
  def apply(graph) do
    exit_nodes =
      Enum.filter(graph.nodes, fn {_id, node} ->
        node.shape == "Msquare" || node.id in ["exit", "end", "Exit", "End"]
      end)

    if exit_nodes == [] do
      [
        Diagnostic.error(
          "terminal_node",
          "Pipeline must have at least one terminal node (shape=Msquare)",
          fix: "Add a node with shape=Msquare"
        )
      ]
    else
      []
    end
  end
end
