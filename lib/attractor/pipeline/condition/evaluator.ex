defmodule Attractor.Pipeline.Condition.Evaluator do
  @moduledoc """
  Evaluates parsed condition clauses against an Outcome and Context.
  """

  alias Attractor.Pipeline.Condition.Parser
  alias Attractor.Pipeline.Condition.Parser.Clause
  alias Attractor.Pipeline.State.{Context, Outcome}

  @spec evaluate(String.t(), Outcome.t(), Context.t()) :: boolean()
  def evaluate("", _outcome, _context), do: true
  def evaluate(nil, _outcome, _context), do: true

  def evaluate(condition, outcome, context) do
    case Parser.parse(condition) do
      {:ok, clauses} -> evaluate_clauses(clauses, outcome, context)
      {:error, _} -> false
    end
  end

  @spec evaluate_clauses([Clause.t()], Outcome.t(), Context.t()) :: boolean()
  def evaluate_clauses(clauses, outcome, context) do
    Enum.all?(clauses, &evaluate_clause(&1, outcome, context))
  end

  defp evaluate_clause(%Clause{key: key, op: op, value: expected}, outcome, context) do
    actual = resolve_key(key, outcome, context)

    case op do
      :eq -> actual == expected
      :neq -> actual != expected
    end
  end

  @spec resolve_key(String.t(), Outcome.t(), Context.t()) :: String.t()
  def resolve_key("outcome", %Outcome{status: status}, _context) do
    Atom.to_string(status)
  end

  def resolve_key("preferred_label", %Outcome{preferred_label: label}, _context) do
    label || ""
  end

  def resolve_key("context." <> path, _outcome, context) do
    # Try with prefix first
    case Context.get(context, "context." <> path) do
      nil ->
        # Try without prefix
        case Context.get(context, path) do
          nil -> ""
          value -> to_string(value)
        end

      value ->
        to_string(value)
    end
  end

  def resolve_key(key, _outcome, context) do
    case Context.get(context, key) do
      nil -> ""
      value -> to_string(value)
    end
  end
end
