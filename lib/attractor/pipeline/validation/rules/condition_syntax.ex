defmodule Attractor.Pipeline.Validation.Rules.ConditionSyntax do
  @behaviour Attractor.Pipeline.Validation.LintRule

  alias Attractor.Pipeline.Condition.Parser
  alias Attractor.Pipeline.Validation.Diagnostic

  @impl true
  def name, do: "condition_syntax"

  @impl true
  def apply(graph) do
    Enum.flat_map(graph.edges, fn edge ->
      if edge.condition == "" do
        []
      else
        case Parser.parse(edge.condition) do
          {:ok, _} ->
            []

          {:error, msg} ->
            [
              Diagnostic.error(
                "condition_syntax",
                "Invalid condition on edge #{edge.from} -> #{edge.to}: #{msg}",
                edge: {edge.from, edge.to}
              )
            ]
        end
      end
    end)
  end
end
