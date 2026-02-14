defmodule Attractor.Agent.Turn.ToolResultsTurn do
  @moduledoc "A turn containing results from one or more tool executions."

  @type t :: %__MODULE__{
          results: [map()],
          timestamp: DateTime.t()
        }

  @enforce_keys [:results]
  defstruct [:results, :timestamp]

  @spec new([map()]) :: t()
  def new(results) do
    %__MODULE__{results: results, timestamp: DateTime.utc_now()}
  end
end
