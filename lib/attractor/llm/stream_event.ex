defmodule Attractor.LLM.StreamEvent do
  @moduledoc """
  Unified stream event. All provider-specific SSE formats are normalized into this model.
  """

  alias Attractor.LLM.{FinishReason, Usage, Response}

  @type event_type ::
          :stream_start
          | :text_start
          | :text_delta
          | :text_end
          | :reasoning_start
          | :reasoning_delta
          | :reasoning_end
          | :tool_call_start
          | :tool_call_delta
          | :tool_call_end
          | :step_finish
          | :finish
          | :error
          | :provider_event
          | String.t()

  @type t :: %__MODULE__{
          type: event_type(),
          delta: String.t() | nil,
          text_id: String.t() | nil,
          reasoning_delta: String.t() | nil,
          tool_call: map() | nil,
          finish_reason: FinishReason.t() | nil,
          usage: Usage.t() | nil,
          response: Response.t() | nil,
          error: Exception.t() | nil,
          raw: map() | nil
        }

  @enforce_keys [:type]
  defstruct [
    :type,
    :delta,
    :text_id,
    :reasoning_delta,
    :tool_call,
    :finish_reason,
    :usage,
    :response,
    :error,
    :raw
  ]
end
