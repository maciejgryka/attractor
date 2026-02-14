defmodule Attractor.Pipeline.Condition do
  @moduledoc """
  Public API for condition expression parsing and evaluation.
  """

  alias Attractor.Pipeline.Condition.{Evaluator, Parser}
  alias Attractor.Pipeline.State.{Context, Outcome}

  @spec parse(String.t()) :: {:ok, [Parser.Clause.t()]} | {:error, String.t()}
  defdelegate parse(condition), to: Parser

  @spec evaluate(String.t(), Outcome.t(), Context.t()) :: boolean()
  defdelegate evaluate(condition, outcome, context), to: Evaluator
end
