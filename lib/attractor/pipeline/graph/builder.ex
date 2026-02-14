defmodule Attractor.Pipeline.Graph.Builder do
  @moduledoc """
  Builds a Graph from a parsed AST. Expands edge chains, merges defaults,
  builds adjacency indexes.
  """

  alias Attractor.Pipeline.DOT.AST
  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.{Edge, Node}

  @spec build(AST.Graph.t()) :: Graph.t()
  def build(%AST.Graph{name: name, statements: stmts}) do
    state = %{
      graph_attrs: %{},
      node_defaults: %{},
      edge_defaults: %{},
      nodes: %{},
      edges: [],
      subgraph_classes: %{}
    }

    state = process_statements(stmts, state, [])
    build_graph(name, state)
  end

  defp process_statements([], state, _scope_classes), do: state

  defp process_statements([stmt | rest], state, scope_classes) do
    state = process_statement(stmt, state, scope_classes)
    process_statements(rest, state, scope_classes)
  end

  defp process_statement(%AST.GraphAttrStmt{attrs: attrs}, state, _scope_classes) do
    %{state | graph_attrs: Map.merge(state.graph_attrs, attrs)}
  end

  defp process_statement(%AST.GraphAttrDecl{key: key, value: value}, state, _scope_classes) do
    %{state | graph_attrs: Map.put(state.graph_attrs, key, to_string(value))}
  end

  defp process_statement(%AST.NodeDefaults{attrs: attrs}, state, _scope_classes) do
    %{state | node_defaults: Map.merge(state.node_defaults, attrs)}
  end

  defp process_statement(%AST.EdgeDefaults{attrs: attrs}, state, _scope_classes) do
    %{state | edge_defaults: Map.merge(state.edge_defaults, attrs)}
  end

  defp process_statement(%AST.NodeStmt{id: id, attrs: attrs}, state, scope_classes) do
    merged_attrs = merge_node_attrs(state.node_defaults, attrs, scope_classes)
    node = Node.from_attrs(id, merged_attrs)
    %{state | nodes: Map.put(state.nodes, id, node)}
  end

  defp process_statement(%AST.EdgeStmt{node_ids: ids, attrs: attrs}, state, scope_classes) do
    merged_attrs = Map.merge(state.edge_defaults, attrs)

    # Ensure all referenced nodes exist
    state = ensure_nodes_exist(ids, state, scope_classes)

    # Expand chained edges: [A, B, C] -> [{A,B}, {B,C}]
    edges = expand_edge_chain(ids, merged_attrs)
    %{state | edges: state.edges ++ edges}
  end

  defp process_statement(%AST.SubgraphStmt{name: name, statements: stmts}, state, scope_classes) do
    # Derive class from subgraph label
    subgraph_class = derive_class(name, stmts)

    new_scope_classes =
      if subgraph_class, do: scope_classes ++ [subgraph_class], else: scope_classes

    # Process subgraph statements with inherited scope
    sub_state = %{state | node_defaults: state.node_defaults, edge_defaults: state.edge_defaults}
    sub_state = process_statements(stmts, sub_state, new_scope_classes)

    # Merge subgraph state back (keeping outer defaults)
    %{
      state
      | graph_attrs: sub_state.graph_attrs,
        nodes: sub_state.nodes,
        edges: sub_state.edges,
        subgraph_classes: sub_state.subgraph_classes
    }
  end

  defp merge_node_attrs(defaults, explicit, scope_classes) do
    merged = Map.merge(defaults, explicit)

    # Add subgraph-derived classes
    if scope_classes != [] do
      existing = Map.get(merged, "class", "")

      all_classes =
        (String.split(existing, ",") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))) ++
          scope_classes

      Map.put(merged, "class", Enum.join(all_classes, ","))
    else
      merged
    end
  end

  defp ensure_nodes_exist(ids, state, scope_classes) do
    Enum.reduce(ids, state, fn id, st ->
      if Map.has_key?(st.nodes, id) do
        st
      else
        attrs = merge_node_attrs(st.node_defaults, %{}, scope_classes)
        node = Node.from_attrs(id, attrs)
        %{st | nodes: Map.put(st.nodes, id, node)}
      end
    end)
  end

  defp expand_edge_chain(ids, attrs) when length(ids) >= 2 do
    ids
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.map(fn [from, to] -> Edge.from_attrs(from, to, attrs) end)
  end

  defp expand_edge_chain(_ids, _attrs), do: []

  defp derive_class(name, stmts) do
    # Check if subgraph has a label
    label =
      Enum.find_value(stmts, fn
        %AST.GraphAttrDecl{key: "label", value: val} -> val
        %AST.GraphAttrStmt{attrs: %{"label" => val}} -> val
        _ -> nil
      end)

    label = label || name

    if label && label != "" do
      label
      |> String.downcase()
      |> String.replace(~r/[^a-z0-9\s-]/, "")
      |> String.replace(~r/\s+/, "-")
      |> String.trim("-")
    else
      nil
    end
  end

  defp build_graph(name, state) do
    outgoing =
      Enum.group_by(state.edges, & &1.from)

    incoming =
      Enum.group_by(state.edges, & &1.to)

    %Graph{
      name: name,
      attrs: state.graph_attrs,
      nodes: state.nodes,
      edges: state.edges,
      outgoing: outgoing,
      incoming: incoming
    }
  end
end
