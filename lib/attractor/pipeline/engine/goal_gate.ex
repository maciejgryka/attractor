defmodule Attractor.Pipeline.Engine.GoalGate do
  @moduledoc """
  Goal gate enforcement: checks that all goal_gate nodes have succeeded
  before allowing the pipeline to exit.
  """

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.Node
  alias Attractor.Pipeline.State.Outcome

  @spec check_goal_gates(Graph.t(), %{String.t() => Outcome.t()}) ::
          {:ok, nil} | {:unsatisfied, Node.t()}
  def check_goal_gates(%Graph{} = graph, node_outcomes) do
    Enum.reduce_while(node_outcomes, {:ok, nil}, fn {node_id, outcome}, acc ->
      node = Graph.get_node(graph, node_id)

      if node && node.goal_gate && !Outcome.success?(outcome) do
        {:halt, {:unsatisfied, node}}
      else
        {:cont, acc}
      end
    end)
  end

  @spec get_retry_target(Node.t(), Graph.t()) :: String.t() | nil
  def get_retry_target(%Node{} = node, %Graph{} = graph) do
    cond do
      node.retry_target != "" && Graph.get_node(graph, node.retry_target) ->
        node.retry_target

      node.fallback_retry_target != "" && Graph.get_node(graph, node.fallback_retry_target) ->
        node.fallback_retry_target

      Map.get(graph.attrs, "retry_target", "") != "" ->
        target = Map.get(graph.attrs, "retry_target")
        if Graph.get_node(graph, target), do: target

      Map.get(graph.attrs, "fallback_retry_target", "") != "" ->
        target = Map.get(graph.attrs, "fallback_retry_target")
        if Graph.get_node(graph, target), do: target

      true ->
        nil
    end
  end
end
