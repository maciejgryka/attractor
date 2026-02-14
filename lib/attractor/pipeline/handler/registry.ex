defmodule Attractor.Pipeline.Handler.Registry do
  @moduledoc """
  Maps type strings and shapes to handler modules.
  Resolution order: explicit type attr -> shape-based mapping -> default handler.
  """

  alias Attractor.Pipeline.Graph.Node
  alias Attractor.Pipeline.Handler

  @shape_to_type %{
    "Mdiamond" => "start",
    "Msquare" => "exit",
    "box" => "codergen",
    "hexagon" => "wait.human",
    "diamond" => "conditional",
    "component" => "parallel",
    "tripleoctagon" => "parallel.fan_in",
    "parallelogram" => "tool",
    "house" => "stack.manager_loop"
  }

  @default_handlers %{
    "start" => Handler.StartHandler,
    "exit" => Handler.ExitHandler,
    "codergen" => Handler.CodergenHandler,
    "wait.human" => Handler.HumanHandler,
    "conditional" => Handler.ConditionalHandler,
    "parallel" => Handler.ParallelHandler,
    "parallel.fan_in" => Handler.FanInHandler,
    "tool" => Handler.ToolHandler,
    "stack.manager_loop" => Handler.ManagerLoopHandler
  }

  @type t :: %__MODULE__{
          handlers: %{String.t() => module()},
          default_handler: module()
        }

  defstruct handlers: @default_handlers,
            default_handler: Handler.CodergenHandler

  @spec new(keyword()) :: t()
  def new(opts \\ []) do
    overrides = Keyword.get(opts, :overrides, %{})

    %__MODULE__{
      handlers: Map.merge(@default_handlers, overrides),
      default_handler: Keyword.get(opts, :default_handler, Handler.CodergenHandler)
    }
  end

  @spec register(t(), String.t(), module()) :: t()
  def register(%__MODULE__{} = reg, type_string, handler_module) do
    %{reg | handlers: Map.put(reg.handlers, type_string, handler_module)}
  end

  @spec resolve(t(), Node.t()) :: module()
  def resolve(%__MODULE__{} = reg, %Node{} = node) do
    cond do
      # 1. Explicit type attribute
      node.type != "" and Map.has_key?(reg.handlers, node.type) ->
        Map.fetch!(reg.handlers, node.type)

      # 2. Shape-based resolution
      true ->
        handler_type = Map.get(@shape_to_type, node.shape, "codergen")

        case Map.get(reg.handlers, handler_type) do
          nil -> reg.default_handler
          handler -> handler
        end
    end
  end

  @spec known_types(t()) :: [String.t()]
  def known_types(%__MODULE__{handlers: handlers}), do: Map.keys(handlers)

  @spec shape_to_type() :: %{String.t() => String.t()}
  def shape_to_type, do: @shape_to_type
end
