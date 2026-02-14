defmodule Attractor.Pipeline.Validation.Rules.EdgeTargetExists do
  @behaviour Attractor.Pipeline.Validation.LintRule

  alias Attractor.Pipeline.Validation.Diagnostic

  @impl true
  def name, do: "edge_target_exists"

  @impl true
  def apply(graph) do
    node_ids = MapSet.new(Map.keys(graph.nodes))

    Enum.flat_map(graph.edges, fn edge ->
      errors = []

      errors =
        if !MapSet.member?(node_ids, edge.from) do
          [
            Diagnostic.error("edge_target_exists", "Edge source '#{edge.from}' does not exist",
              edge: {edge.from, edge.to}
            )
            | errors
          ]
        else
          errors
        end

      errors =
        if !MapSet.member?(node_ids, edge.to) do
          [
            Diagnostic.error("edge_target_exists", "Edge target '#{edge.to}' does not exist",
              edge: {edge.from, edge.to}
            )
            | errors
          ]
        else
          errors
        end

      errors
    end)
  end
end
