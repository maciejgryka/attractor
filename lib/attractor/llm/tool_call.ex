defmodule Attractor.LLM.ToolCall do
  @moduledoc """
  A tool call extracted from a model response.
  """

  @type t :: %__MODULE__{
          id: String.t(),
          name: String.t(),
          arguments: map(),
          raw_arguments: String.t() | nil
        }

  @enforce_keys [:id, :name, :arguments]
  defstruct [:id, :name, :arguments, :raw_arguments]
end
