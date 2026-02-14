defmodule Attractor.Pipeline.Validation.Validator do
  @moduledoc """
  Main validation API. Runs all lint rules against a graph.
  """

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Validation.Diagnostic
  alias Attractor.Pipeline.Validation.Rules

  @built_in_rules [
    Rules.StartNode,
    Rules.TerminalNode,
    Rules.Reachability,
    Rules.EdgeTargetExists,
    Rules.StartNoIncoming,
    Rules.ExitNoOutgoing,
    Rules.ConditionSyntax,
    Rules.TypeKnown,
    Rules.RetryTargetExists,
    Rules.GoalGateHasRetry,
    Rules.PromptOnLlmNodes
  ]

  @spec validate(Graph.t(), [module()]) :: [Diagnostic.t()]
  def validate(%Graph{} = graph, extra_rules \\ []) do
    rules = @built_in_rules ++ extra_rules

    Enum.flat_map(rules, fn rule ->
      rule.apply(graph)
    end)
  end

  @spec validate_or_raise!(Graph.t(), [module()]) :: [Diagnostic.t()]
  def validate_or_raise!(%Graph{} = graph, extra_rules \\ []) do
    diagnostics = validate(graph, extra_rules)
    errors = Enum.filter(diagnostics, &(&1.severity == :error))

    if errors != [] do
      messages = Enum.map(errors, &"[#{&1.rule}] #{&1.message}") |> Enum.join("\n")
      raise "Validation failed:\n#{messages}"
    end

    diagnostics
  end

  @spec has_errors?([Diagnostic.t()]) :: boolean()
  def has_errors?(diagnostics) do
    Enum.any?(diagnostics, &(&1.severity == :error))
  end
end
