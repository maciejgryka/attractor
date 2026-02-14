defmodule Attractor.LLM.Tool do
  @moduledoc """
  Tool definition. Active tools have an `execute` handler; passive tools do not.
  """

  @type t :: %__MODULE__{
          name: String.t(),
          description: String.t(),
          parameters: map(),
          execute: (map() -> any()) | nil
        }

  @enforce_keys [:name, :description, :parameters]
  defstruct [:name, :description, :parameters, :execute]

  @doc "Validate that a tool name is a valid identifier."
  @spec valid_name?(String.t()) :: boolean()
  def valid_name?(name) do
    Regex.match?(~r/^[a-zA-Z][a-zA-Z0-9_]{0,63}$/, name)
  end
end
