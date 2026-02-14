defmodule Attractor.LLM.ToolResult do
  @moduledoc """
  The result of executing a tool call.
  """

  @type t :: %__MODULE__{
          tool_call_id: String.t(),
          content: String.t() | map() | list(),
          is_error: boolean()
        }

  @enforce_keys [:tool_call_id, :content]
  defstruct [:tool_call_id, :content, is_error: false]
end
