defmodule Attractor.Agent.Event do
  @moduledoc "Typed session event emitted by the agent loop."

  @type event_kind ::
          :session_start
          | :session_end
          | :user_input
          | :assistant_text_start
          | :assistant_text_delta
          | :assistant_text_end
          | :tool_call_start
          | :tool_call_output_delta
          | :tool_call_end
          | :steering_injected
          | :turn_limit
          | :loop_detection
          | :error
          | :warning

  @type t :: %__MODULE__{
          kind: event_kind(),
          timestamp: DateTime.t(),
          session_id: String.t(),
          data: map()
        }

  @enforce_keys [:kind, :session_id]
  defstruct [:kind, :session_id, :timestamp, data: %{}]

  @spec new(event_kind(), String.t(), map()) :: t()
  def new(kind, session_id, data \\ %{}) do
    %__MODULE__{
      kind: kind,
      session_id: session_id,
      timestamp: DateTime.utc_now(),
      data: data
    }
  end
end
