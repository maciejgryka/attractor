defmodule Attractor.LLM.ToolChoice do
  @moduledoc """
  Controls whether and how the model uses tools.
  """

  @type mode :: :auto | :none | :required | :named

  @type t :: %__MODULE__{
          mode: mode(),
          tool_name: String.t() | nil
        }

  @enforce_keys [:mode]
  defstruct [:mode, :tool_name]

  @spec auto() :: t()
  def auto, do: %__MODULE__{mode: :auto}

  @spec none() :: t()
  def none, do: %__MODULE__{mode: :none}

  @spec required() :: t()
  def required, do: %__MODULE__{mode: :required}

  @spec named(String.t()) :: t()
  def named(tool_name), do: %__MODULE__{mode: :named, tool_name: tool_name}
end
