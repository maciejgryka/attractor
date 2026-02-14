defmodule Attractor.LLM.ModelInfo do
  @moduledoc """
  Advisory model catalog entry.
  """

  @type t :: %__MODULE__{
          id: String.t(),
          provider: String.t(),
          display_name: String.t(),
          context_window: non_neg_integer(),
          max_output: non_neg_integer() | nil,
          supports_tools: boolean(),
          supports_vision: boolean(),
          supports_reasoning: boolean(),
          input_cost_per_million: float() | nil,
          output_cost_per_million: float() | nil,
          aliases: [String.t()]
        }

  @enforce_keys [:id, :provider, :display_name, :context_window]
  defstruct [
    :id,
    :provider,
    :display_name,
    :context_window,
    :max_output,
    :input_cost_per_million,
    :output_cost_per_million,
    supports_tools: false,
    supports_vision: false,
    supports_reasoning: false,
    aliases: []
  ]
end
