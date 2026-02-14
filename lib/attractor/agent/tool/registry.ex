defmodule Attractor.Agent.Tool.Registry do
  @moduledoc "Registry for tool definitions and executors. Latest registration wins on collision."

  alias Attractor.Agent.Tool.{Definition, RegisteredTool}

  @type t :: %__MODULE__{
          tools: %{String.t() => RegisteredTool.t()}
        }

  defstruct tools: %{}

  @spec new() :: t()
  def new, do: %__MODULE__{}

  @doc "Register a tool. Replaces any existing tool with the same name."
  @spec register(t(), RegisteredTool.t()) :: t()
  def register(%__MODULE__{} = registry, %RegisteredTool{} = tool) do
    %{registry | tools: Map.put(registry.tools, tool.definition.name, tool)}
  end

  @doc "Unregister a tool by name."
  @spec unregister(t(), String.t()) :: t()
  def unregister(%__MODULE__{} = registry, name) do
    %{registry | tools: Map.delete(registry.tools, name)}
  end

  @doc "Look up a registered tool by name."
  @spec get(t(), String.t()) :: RegisteredTool.t() | nil
  def get(%__MODULE__{} = registry, name) do
    Map.get(registry.tools, name)
  end

  @doc "Return all tool definitions (for sending to the LLM)."
  @spec definitions(t()) :: [Definition.t()]
  def definitions(%__MODULE__{} = registry) do
    registry.tools
    |> Map.values()
    |> Enum.map(& &1.definition)
    |> Enum.sort_by(& &1.name)
  end

  @doc "Return all registered tool names."
  @spec names(t()) :: [String.t()]
  def names(%__MODULE__{} = registry) do
    registry.tools |> Map.keys() |> Enum.sort()
  end
end
