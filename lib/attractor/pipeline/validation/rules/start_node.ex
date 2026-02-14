defmodule Attractor.Pipeline.Validation.Rules.StartNode do
  @behaviour Attractor.Pipeline.Validation.LintRule

  alias Attractor.Pipeline.Validation.Diagnostic

  @impl true
  def name, do: "start_node"

  @impl true
  def apply(graph) do
    start_nodes =
      Enum.filter(graph.nodes, fn {_id, node} ->
        node.shape == "Mdiamond" || node.id in ["start", "Start"]
      end)

    case length(start_nodes) do
      0 ->
        [
          Diagnostic.error(
            "start_node",
            "Pipeline must have exactly one start node (shape=Mdiamond)",
            fix: "Add a node with shape=Mdiamond"
          )
        ]

      1 ->
        []

      n ->
        [
          Diagnostic.error("start_node", "Pipeline has #{n} start nodes; exactly one is required")
        ]
    end
  end
end
