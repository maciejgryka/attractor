defmodule Attractor.Pipeline.Validation.Rules.Reachability do
  @behaviour Attractor.Pipeline.Validation.LintRule

  alias Attractor.Pipeline.Graph.Query
  alias Attractor.Pipeline.Validation.Diagnostic

  @impl true
  def name, do: "reachability"

  @impl true
  def apply(graph) do
    case Query.find_start_node(graph) do
      {:ok, start_node} ->
        reachable = Query.reachable_from(graph, start_node.id)
        all_ids = MapSet.new(Map.keys(graph.nodes))
        unreachable = MapSet.difference(all_ids, reachable)

        Enum.map(unreachable, fn id ->
          Diagnostic.error("reachability", "Node '#{id}' is not reachable from start node",
            node_id: id
          )
        end)

      {:error, _} ->
        # start_node rule will catch this
        []
    end
  end
end
