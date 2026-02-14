defmodule Attractor.Pipeline.Validation.Rules.StartNoIncoming do
  @behaviour Attractor.Pipeline.Validation.LintRule

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.Query
  alias Attractor.Pipeline.Validation.Diagnostic

  @impl true
  def name, do: "start_no_incoming"

  @impl true
  def apply(graph) do
    case Query.find_start_node(graph) do
      {:ok, start_node} ->
        incoming = Graph.incoming_edges(graph, start_node.id)

        if incoming != [] do
          [
            Diagnostic.error(
              "start_no_incoming",
              "Start node '#{start_node.id}' has incoming edges",
              node_id: start_node.id,
              fix: "Remove edges pointing to the start node"
            )
          ]
        else
          []
        end

      {:error, _} ->
        []
    end
  end
end
