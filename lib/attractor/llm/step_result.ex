defmodule Attractor.LLM.StepResult do
  @moduledoc """
  Result of a single LLM round within a multi-step operation.
  """

  alias Attractor.LLM.{FinishReason, Usage, Response, ToolCall, ToolResult, Warning}

  @type t :: %__MODULE__{
          text: String.t(),
          reasoning: String.t() | nil,
          tool_calls: [ToolCall.t()],
          tool_results: [ToolResult.t()],
          finish_reason: FinishReason.t(),
          usage: Usage.t(),
          response: Response.t(),
          warnings: [Warning.t()]
        }

  @enforce_keys [:text, :finish_reason, :usage, :response]
  defstruct [
    :text,
    :reasoning,
    :finish_reason,
    :usage,
    :response,
    tool_calls: [],
    tool_results: [],
    warnings: []
  ]
end
