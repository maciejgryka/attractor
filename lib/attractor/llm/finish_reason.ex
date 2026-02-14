defmodule Attractor.LLM.FinishReason do
  @moduledoc """
  Dual representation of why generation stopped: unified reason + provider raw value.
  """

  @type reason :: :stop | :length | :tool_calls | :content_filter | :error | :other

  @type t :: %__MODULE__{
          reason: reason(),
          raw: String.t() | nil
        }

  @enforce_keys [:reason]
  defstruct [:reason, :raw]

  @doc "Create a FinishReason from a unified reason atom."
  @spec new(reason(), String.t() | nil) :: t()
  def new(reason, raw \\ nil) do
    %__MODULE__{reason: reason, raw: raw}
  end
end
