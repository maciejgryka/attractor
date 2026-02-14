defmodule Attractor.Pipeline.Graph.Query do
  @moduledoc """
  Graph query utilities: BFS, DFS, reachability, find start/exit nodes.
  """

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.Node

  @spec find_start_node(Graph.t()) :: {:ok, Node.t()} | {:error, String.t()}
  def find_start_node(%Graph{nodes: nodes}) do
    # 1. Find by shape=Mdiamond
    by_shape =
      Enum.find_value(nodes, fn {_id, node} ->
        if node.shape == "Mdiamond", do: node
      end)

    if by_shape do
      {:ok, by_shape}
    else
      # 2. Find by id "start" or "Start"
      case Map.get(nodes, "start") || Map.get(nodes, "Start") do
        nil -> {:error, "No start node found (shape=Mdiamond or id=start)"}
        node -> {:ok, node}
      end
    end
  end

  @spec find_exit_nodes(Graph.t()) :: [Node.t()]
  def find_exit_nodes(%Graph{nodes: nodes}) do
    Enum.flat_map(nodes, fn {_id, node} ->
      if node.shape == "Msquare" || node.id in ["exit", "end", "Exit", "End"] do
        [node]
      else
        []
      end
    end)
  end

  @spec is_terminal?(Node.t()) :: boolean()
  def is_terminal?(%Node{shape: "Msquare"}), do: true
  def is_terminal?(%Node{id: id}) when id in ["exit", "end", "Exit", "End"], do: true
  def is_terminal?(_), do: false

  @spec reachable_from(Graph.t(), String.t()) :: MapSet.t()
  def reachable_from(%Graph{} = graph, start_id) do
    bfs(graph, [start_id], MapSet.new())
  end

  @spec bfs(Graph.t(), [String.t()], MapSet.t()) :: MapSet.t()
  defp bfs(_graph, [], visited), do: visited

  defp bfs(graph, [current | rest], visited) do
    if MapSet.member?(visited, current) do
      bfs(graph, rest, visited)
    else
      visited = MapSet.put(visited, current)
      neighbors = Graph.outgoing_edges(graph, current) |> Enum.map(& &1.to)
      bfs(graph, rest ++ neighbors, visited)
    end
  end

  @spec topological_sort(Graph.t()) :: {:ok, [String.t()]} | {:error, String.t()}
  def topological_sort(%Graph{} = graph) do
    node_ids = Graph.node_ids(graph)

    in_degree =
      Enum.reduce(node_ids, %{}, fn id, acc ->
        count = length(Graph.incoming_edges(graph, id))
        Map.put(acc, id, count)
      end)

    queue = for {id, 0} <- in_degree, do: id
    do_topo_sort(graph, queue, in_degree, [])
  end

  defp do_topo_sort(_graph, [], _in_degree, acc) do
    {:ok, Enum.reverse(acc)}
  end

  defp do_topo_sort(graph, [current | rest], in_degree, acc) do
    neighbors = Graph.outgoing_edges(graph, current) |> Enum.map(& &1.to)

    in_degree =
      Enum.reduce(neighbors, in_degree, fn id, deg ->
        Map.update!(deg, id, &(&1 - 1))
      end)

    new_queue = for n <- neighbors, Map.get(in_degree, n) == 0, do: n
    do_topo_sort(graph, rest ++ new_queue, in_degree, [current | acc])
  end

  @spec dfs(Graph.t(), String.t()) :: [String.t()]
  def dfs(%Graph{} = graph, start_id) do
    do_dfs(graph, [start_id], MapSet.new(), [])
    |> Enum.reverse()
  end

  defp do_dfs(_graph, [], _visited, acc), do: acc

  defp do_dfs(graph, [current | rest], visited, acc) do
    if MapSet.member?(visited, current) do
      do_dfs(graph, rest, visited, acc)
    else
      visited = MapSet.put(visited, current)
      neighbors = Graph.outgoing_edges(graph, current) |> Enum.map(& &1.to)
      do_dfs(graph, neighbors ++ rest, visited, [current | acc])
    end
  end
end
