defmodule Attractor.Pipeline.State.Fidelity do
  @moduledoc """
  Fidelity resolution for context carryover between pipeline nodes.
  """

  @valid_modes ~w(full truncate compact summary:low summary:medium summary:high)

  @spec valid?(String.t()) :: boolean()
  def valid?(mode), do: mode in @valid_modes

  @spec valid_modes() :: [String.t()]
  def valid_modes, do: @valid_modes

  @spec resolve(map(), map(), map()) :: String.t()
  def resolve(edge_attrs, node_attrs, graph_attrs) do
    cond do
      Map.get(edge_attrs, "fidelity", "") != "" ->
        Map.get(edge_attrs, "fidelity")

      Map.get(node_attrs, "fidelity", "") != "" ->
        Map.get(node_attrs, "fidelity")

      Map.get(graph_attrs, "default_fidelity", "") != "" ->
        Map.get(graph_attrs, "default_fidelity")

      true ->
        "compact"
    end
  end
end
