defmodule Attractor.Agent.Turn.SystemTurn do
  @moduledoc "A system-injected turn."

  @type t :: %__MODULE__{
          content: String.t(),
          timestamp: DateTime.t()
        }

  @enforce_keys [:content]
  defstruct [:content, :timestamp]

  @spec new(String.t()) :: t()
  def new(content) do
    %__MODULE__{content: content, timestamp: DateTime.utc_now()}
  end
end
