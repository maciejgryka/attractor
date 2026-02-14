defmodule Attractor.LLM.ResponseFormat do
  @moduledoc """
  Controls the response format: text, json, or json_schema.
  """

  @type format_type :: :text | :json | :json_schema

  @type t :: %__MODULE__{
          type: format_type(),
          json_schema: map() | nil,
          strict: boolean()
        }

  @enforce_keys [:type]
  defstruct [:type, :json_schema, strict: false]

  @spec text() :: t()
  def text, do: %__MODULE__{type: :text}

  @spec json() :: t()
  def json, do: %__MODULE__{type: :json}

  @spec json_schema(map(), boolean()) :: t()
  def json_schema(schema, strict \\ false) do
    %__MODULE__{type: :json_schema, json_schema: schema, strict: strict}
  end
end
