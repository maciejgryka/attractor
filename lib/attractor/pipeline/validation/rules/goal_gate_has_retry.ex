defmodule Attractor.Pipeline.Validation.Rules.GoalGateHasRetry do
  @behaviour Attractor.Pipeline.Validation.LintRule

  alias Attractor.Pipeline.Validation.Diagnostic

  @impl true
  def name, do: "goal_gate_has_retry"

  @impl true
  def apply(graph) do
    has_graph_retry =
      Map.get(graph.attrs, "retry_target", "") != "" ||
        Map.get(graph.attrs, "fallback_retry_target", "") != ""

    Enum.flat_map(graph.nodes, fn {_id, node} ->
      if node.goal_gate do
        has_node_retry =
          node.retry_target != "" || node.fallback_retry_target != ""

        if !has_node_retry && !has_graph_retry do
          [
            Diagnostic.warning(
              "goal_gate_has_retry",
              "Node '#{node.id}' has goal_gate=true but no retry_target",
              node_id: node.id,
              fix: "Add retry_target attribute to the node or graph"
            )
          ]
        else
          []
        end
      else
        []
      end
    end)
  end
end
