defmodule Attractor.LLM.Request do
  @moduledoc """
  The single input type for both `complete/2` and `stream/2`.
  """

  alias Attractor.LLM.{Message, ResponseFormat, ToolChoice}

  @type t :: %__MODULE__{
          model: String.t(),
          messages: [Message.t()],
          provider: String.t() | nil,
          tools: [map()] | nil,
          tool_choice: ToolChoice.t() | nil,
          response_format: ResponseFormat.t() | nil,
          temperature: float() | nil,
          top_p: float() | nil,
          max_tokens: non_neg_integer() | nil,
          stop_sequences: [String.t()] | nil,
          reasoning_effort: String.t() | nil,
          metadata: map() | nil,
          provider_options: map() | nil
        }

  @enforce_keys [:model, :messages]
  defstruct [
    :model,
    :messages,
    :provider,
    :tools,
    :tool_choice,
    :response_format,
    :temperature,
    :top_p,
    :max_tokens,
    :stop_sequences,
    :reasoning_effort,
    :metadata,
    :provider_options
  ]
end
