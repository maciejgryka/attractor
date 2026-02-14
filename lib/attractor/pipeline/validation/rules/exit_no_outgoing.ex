defmodule Attractor.Pipeline.Validation.Rules.ExitNoOutgoing do
  @behaviour Attractor.Pipeline.Validation.LintRule

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.Query
  alias Attractor.Pipeline.Validation.Diagnostic

  @impl true
  def name, do: "exit_no_outgoing"

  @impl true
  def apply(graph) do
    Query.find_exit_nodes(graph)
    |> Enum.flat_map(fn exit_node ->
      outgoing = Graph.outgoing_edges(graph, exit_node.id)

      if outgoing == [] do
        []
      else
        [
          Diagnostic.error("exit_no_outgoing", "Exit node '#{exit_node.id}' has outgoing edges",
            node_id: exit_node.id,
            fix: "Remove edges from the exit node"
          )
        ]
      end
    end)
  end
end
