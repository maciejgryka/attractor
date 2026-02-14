defmodule Attractor.Pipeline.Engine.EdgeSelector do
  @moduledoc """
  Five-step edge selection algorithm from spec Section 3.3.
  """

  alias Attractor.Pipeline.Condition.Evaluator
  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.Edge
  alias Attractor.Pipeline.State.{Context, Outcome}

  @spec select_edge(Graph.t(), String.t(), Outcome.t(), Context.t()) :: Edge.t() | nil
  def select_edge(graph, node_id, outcome, context) do
    edges = Graph.outgoing_edges(graph, node_id)

    if edges == [] do
      nil
    else
      # Step 1: Condition matching
      condition_matched =
        Enum.filter(edges, fn edge ->
          edge.condition != "" && Evaluator.evaluate(edge.condition, outcome, context)
        end)

      if condition_matched != [] do
        best_by_weight_then_lexical(condition_matched)
      else
        # Step 2: Preferred label
        preferred =
          if outcome.preferred_label != "" do
            Enum.find(edges, fn edge ->
              normalize_label(edge.label) == normalize_label(outcome.preferred_label)
            end)
          end

        if preferred do
          preferred
        else
          # Step 3: Suggested next IDs
          suggested =
            if outcome.suggested_next_ids != [] do
              Enum.find_value(outcome.suggested_next_ids, fn suggested_id ->
                Enum.find(edges, fn edge -> edge.to == suggested_id end)
              end)
            end

          if suggested do
            suggested
          else
            # Step 4 & 5: Weight with lexical tiebreak (unconditional edges only)
            unconditional = Enum.filter(edges, fn edge -> edge.condition == "" end)

            if unconditional != [] do
              best_by_weight_then_lexical(unconditional)
            else
              # Fallback: any edge
              best_by_weight_then_lexical(edges)
            end
          end
        end
      end
    end
  end

  @spec best_by_weight_then_lexical([Edge.t()]) :: Edge.t() | nil
  def best_by_weight_then_lexical([]), do: nil

  def best_by_weight_then_lexical(edges) do
    edges
    |> Enum.sort_by(fn edge -> {-edge.weight, edge.to} end)
    |> hd()
  end

  @spec normalize_label(String.t()) :: String.t()
  def normalize_label(label) do
    label
    |> String.downcase()
    |> String.trim()
    |> String.replace(~r/^\[\w\]\s*/, "")
    |> String.replace(~r/^\w\)\s*/, "")
    |> String.replace(~r/^\w\s-\s*/, "")
  end
end
