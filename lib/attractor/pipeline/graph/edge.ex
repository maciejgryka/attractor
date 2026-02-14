defmodule Attractor.Pipeline.Graph.Edge do
  @moduledoc """
  An edge in the pipeline graph. Represents a transition between nodes.
  """

  @type t :: %__MODULE__{
          from: String.t(),
          to: String.t(),
          label: String.t(),
          condition: String.t(),
          weight: integer(),
          fidelity: String.t(),
          thread_id: String.t(),
          loop_restart: boolean(),
          attrs: %{String.t() => any()}
        }

  @enforce_keys [:from, :to]
  defstruct from: "",
            to: "",
            label: "",
            condition: "",
            weight: 0,
            fidelity: "",
            thread_id: "",
            loop_restart: false,
            attrs: %{}

  @known_attrs ~w(label condition weight fidelity thread_id loop_restart)

  @spec from_attrs(String.t(), String.t(), map()) :: t()
  def from_attrs(from, to, attrs) when is_map(attrs) do
    %__MODULE__{
      from: from,
      to: to,
      label: Map.get(attrs, "label", ""),
      condition: Map.get(attrs, "condition", ""),
      weight: parse_int(Map.get(attrs, "weight", "0")),
      fidelity: Map.get(attrs, "fidelity", ""),
      thread_id: Map.get(attrs, "thread_id", ""),
      loop_restart: parse_bool(Map.get(attrs, "loop_restart", "false")),
      attrs: Map.drop(attrs, @known_attrs)
    }
  end

  defp parse_int(val) when is_integer(val), do: val
  defp parse_int(val) when is_binary(val), do: String.to_integer(val)
  defp parse_int(_), do: 0

  defp parse_bool(true), do: true
  defp parse_bool("true"), do: true
  defp parse_bool(_), do: false
end
