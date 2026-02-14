defmodule Attractor.Pipeline.Validation.Rules.RetryTargetExists do
  @behaviour Attractor.Pipeline.Validation.LintRule

  alias Attractor.Pipeline.Validation.Diagnostic

  @impl true
  def name, do: "retry_target_exists"

  @impl true
  def apply(graph) do
    node_ids = MapSet.new(Map.keys(graph.nodes))

    Enum.flat_map(graph.nodes, fn {_id, node} ->
      errors = []

      errors =
        if node.retry_target != "" && !MapSet.member?(node_ids, node.retry_target) do
          [
            Diagnostic.warning(
              "retry_target_exists",
              "Node '#{node.id}' retry_target '#{node.retry_target}' does not exist",
              node_id: node.id
            )
            | errors
          ]
        else
          errors
        end

      if node.fallback_retry_target != "" && !MapSet.member?(node_ids, node.fallback_retry_target) do
        [
          Diagnostic.warning(
            "retry_target_exists",
            "Node '#{node.id}' fallback_retry_target '#{node.fallback_retry_target}' does not exist",
            node_id: node.id
          )
          | errors
        ]
      else
        errors
      end
    end)
  end
end
