defmodule Attractor.LLM.TimeoutConfig do
  @moduledoc """
  Timeout configuration for LLM operations.
  """

  @type t :: %__MODULE__{
          total: non_neg_integer() | nil,
          per_step: non_neg_integer() | nil
        }

  defstruct [:total, :per_step]
end
