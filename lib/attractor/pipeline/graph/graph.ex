defmodule Attractor.Pipeline.Graph do
  @moduledoc """
  Immutable pipeline graph. Contains nodes, edges, and precomputed adjacency indexes.
  """

  alias Attractor.Pipeline.Graph.{Edge, Node}

  @type t :: %__MODULE__{
          name: String.t(),
          attrs: %{String.t() => any()},
          nodes: %{String.t() => Node.t()},
          edges: [Edge.t()],
          outgoing: %{String.t() => [Edge.t()]},
          incoming: %{String.t() => [Edge.t()]}
        }

  defstruct name: "",
            attrs: %{},
            nodes: %{},
            edges: [],
            outgoing: %{},
            incoming: %{}

  @spec goal(t()) :: String.t()
  def goal(%__MODULE__{attrs: attrs}), do: Map.get(attrs, "goal", "")

  @spec label(t()) :: String.t()
  def label(%__MODULE__{attrs: attrs}), do: Map.get(attrs, "label", "")

  @spec model_stylesheet(t()) :: String.t()
  def model_stylesheet(%__MODULE__{attrs: attrs}), do: Map.get(attrs, "model_stylesheet", "")

  @spec outgoing_edges(t(), String.t()) :: [Edge.t()]
  def outgoing_edges(%__MODULE__{outgoing: outgoing}, node_id) do
    Map.get(outgoing, node_id, [])
  end

  @spec incoming_edges(t(), String.t()) :: [Edge.t()]
  def incoming_edges(%__MODULE__{incoming: incoming}, node_id) do
    Map.get(incoming, node_id, [])
  end

  @spec node_ids(t()) :: [String.t()]
  def node_ids(%__MODULE__{nodes: nodes}), do: Map.keys(nodes)

  @spec get_node(t(), String.t()) :: Node.t() | nil
  def get_node(%__MODULE__{nodes: nodes}, id), do: Map.get(nodes, id)

  @spec update_node(t(), String.t(), (Node.t() -> Node.t())) :: t()
  def update_node(%__MODULE__{} = graph, node_id, fun) do
    case Map.get(graph.nodes, node_id) do
      nil ->
        graph

      node ->
        updated = fun.(node)
        %{graph | nodes: Map.put(graph.nodes, node_id, updated)}
    end
  end

  @spec update_all_nodes(t(), (Node.t() -> Node.t())) :: t()
  def update_all_nodes(%__MODULE__{} = graph, fun) do
    nodes = Map.new(graph.nodes, fn {id, node} -> {id, fun.(node)} end)
    %{graph | nodes: nodes}
  end
end
