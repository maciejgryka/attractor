defmodule Attractor.Agent.Turn.SteeringTurn do
  @moduledoc "A steering message injected between tool rounds."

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
