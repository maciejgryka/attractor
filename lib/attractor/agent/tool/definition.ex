defmodule Attractor.Agent.Tool.Definition do
  @moduledoc "Tool definition and registered tool structs."

  @type t :: %__MODULE__{
          name: String.t(),
          description: String.t(),
          parameters: map()
        }

  @enforce_keys [:name, :description, :parameters]
  defstruct [:name, :description, :parameters]

  @spec new(String.t(), String.t(), map()) :: t()
  def new(name, description, parameters) do
    %__MODULE__{name: name, description: description, parameters: parameters}
  end
end

defmodule Attractor.Agent.Tool.RegisteredTool do
  @moduledoc "A tool definition paired with its executor function."

  alias Attractor.Agent.Tool.Definition

  @type executor :: (map(), term() -> {:ok, String.t()} | {:error, String.t()})

  @type t :: %__MODULE__{
          definition: Definition.t(),
          executor: executor()
        }

  @enforce_keys [:definition, :executor]
  defstruct [:definition, :executor]

  @spec new(Definition.t(), executor()) :: t()
  def new(definition, executor) do
    %__MODULE__{definition: definition, executor: executor}
  end
end
