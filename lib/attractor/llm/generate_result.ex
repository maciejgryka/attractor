defmodule Attractor.LLM.GenerateResult do
  @moduledoc """
  Result of a high-level `generate/1` call, including multi-step tool loop results.
  """

  alias Attractor.LLM.{FinishReason, Response, StepResult, ToolCall, ToolResult, Usage}

  @type t :: %__MODULE__{
          text: String.t(),
          reasoning: String.t() | nil,
          tool_calls: [ToolCall.t()],
          tool_results: [ToolResult.t()],
          finish_reason: FinishReason.t(),
          usage: Usage.t(),
          total_usage: Usage.t(),
          steps: [StepResult.t()],
          response: Response.t(),
          output: any() | nil
        }

  @enforce_keys [:text, :finish_reason, :usage, :total_usage, :steps, :response]
  defstruct [
    :text,
    :reasoning,
    :finish_reason,
    :usage,
    :total_usage,
    :steps,
    :response,
    :output,
    tool_calls: [],
    tool_results: []
  ]
end
