defmodule Attractor.Pipeline.Validation.Rules.TypeKnown do
  @behaviour Attractor.Pipeline.Validation.LintRule

  alias Attractor.Pipeline.Handler.Registry, as: HandlerRegistry
  alias Attractor.Pipeline.Validation.Diagnostic

  @impl true
  def name, do: "type_known"

  @impl true
  def apply(graph) do
    registry = HandlerRegistry.new()
    known = HandlerRegistry.known_types(registry)

    Enum.flat_map(graph.nodes, fn {_id, node} ->
      if node.type != "" && node.type not in known do
        [
          Diagnostic.warning("type_known", "Node '#{node.id}' has unknown type '#{node.type}'",
            node_id: node.id
          )
        ]
      else
        []
      end
    end)
  end
end
