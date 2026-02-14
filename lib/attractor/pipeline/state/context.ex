defmodule Attractor.Pipeline.State.Context do
  @moduledoc """
  Immutable key-value context shared across all stages during a pipeline run.
  In Elixir, immutability is free — cloning is just passing the struct.
  """

  @type t :: %__MODULE__{
          values: %{String.t() => any()},
          logs: [String.t()]
        }

  defstruct values: %{}, logs: []

  @spec new(map()) :: t()
  def new(initial_values \\ %{}) do
    %__MODULE__{values: initial_values}
  end

  @spec set(t(), String.t(), any()) :: t()
  def set(%__MODULE__{} = ctx, key, value) do
    %{ctx | values: Map.put(ctx.values, key, value)}
  end

  @spec get(t(), String.t(), any()) :: any()
  def get(%__MODULE__{values: values}, key, default \\ nil) do
    Map.get(values, key, default)
  end

  @spec get_string(t(), String.t(), String.t()) :: String.t()
  def get_string(%__MODULE__{} = ctx, key, default \\ "") do
    case get(ctx, key) do
      nil -> default
      value -> to_string(value)
    end
  end

  @spec append_log(t(), String.t()) :: t()
  def append_log(%__MODULE__{} = ctx, entry) do
    %{ctx | logs: ctx.logs ++ [entry]}
  end

  @spec snapshot(t()) :: map()
  def snapshot(%__MODULE__{values: values}), do: values

  @spec clone(t()) :: t()
  def clone(%__MODULE__{} = ctx), do: ctx

  @spec apply_updates(t(), map()) :: t()
  def apply_updates(%__MODULE__{} = ctx, updates) when is_map(updates) do
    %{ctx | values: Map.merge(ctx.values, updates)}
  end
end
