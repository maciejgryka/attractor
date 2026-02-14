defmodule Attractor.Agent.Turn.AssistantTurn do
  @moduledoc "An assistant response turn with optional tool calls and reasoning."

  @type t :: %__MODULE__{
          content: String.t() | nil,
          tool_calls: [map()],
          reasoning: String.t() | nil,
          usage: map() | nil,
          response_id: String.t() | nil,
          timestamp: DateTime.t()
        }

  @enforce_keys []
  defstruct content: nil,
            tool_calls: [],
            reasoning: nil,
            usage: nil,
            response_id: nil,
            timestamp: nil

  @spec new(keyword()) :: t()
  def new(attrs \\ []) do
    struct!(__MODULE__, Keyword.put_new(attrs, :timestamp, DateTime.utc_now()))
  end
end
