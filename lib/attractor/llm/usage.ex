defmodule Attractor.LLM.Usage do
  @moduledoc """
  Token usage tracking. Supports addition for aggregation across multi-step operations.
  """

  @type t :: %__MODULE__{
          input_tokens: non_neg_integer(),
          output_tokens: non_neg_integer(),
          total_tokens: non_neg_integer(),
          reasoning_tokens: non_neg_integer() | nil,
          cache_read_tokens: non_neg_integer() | nil,
          cache_write_tokens: non_neg_integer() | nil,
          raw: map() | nil
        }

  defstruct input_tokens: 0,
            output_tokens: 0,
            total_tokens: 0,
            reasoning_tokens: nil,
            cache_read_tokens: nil,
            cache_write_tokens: nil,
            raw: nil

  @doc "Add two Usage structs together, summing all integer fields."
  @spec add(t(), t()) :: t()
  def add(%__MODULE__{} = a, %__MODULE__{} = b) do
    %__MODULE__{
      input_tokens: a.input_tokens + b.input_tokens,
      output_tokens: a.output_tokens + b.output_tokens,
      total_tokens: a.total_tokens + b.total_tokens,
      reasoning_tokens: add_optional(a.reasoning_tokens, b.reasoning_tokens),
      cache_read_tokens: add_optional(a.cache_read_tokens, b.cache_read_tokens),
      cache_write_tokens: add_optional(a.cache_write_tokens, b.cache_write_tokens),
      raw: nil
    }
  end

  defp add_optional(nil, nil), do: nil
  defp add_optional(a, nil), do: a
  defp add_optional(nil, b), do: b
  defp add_optional(a, b), do: a + b
end
