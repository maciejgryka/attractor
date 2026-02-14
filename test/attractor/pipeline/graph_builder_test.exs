defmodule Attractor.Pipeline.Graph.BuilderTest do
  use ExUnit.Case, async: true

  alias Attractor.Pipeline.DOT.Parser
  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.Builder

  defp build(source) do
    {:ok, ast} = Parser.parse(source)
    Builder.build(ast)
  end

  test "builds graph with nodes and edges from simple pipeline" do
    graph =
      build("""
      digraph Simple {
        graph [goal="Run tests"]
        start [shape=Mdiamond, label="Start"]
        exit [shape=Msquare, label="Exit"]
        run_tests [label="Run Tests", prompt="Run the test suite"]
        start -> run_tests -> exit
      }
      """)

    assert map_size(graph.nodes) == 3
    assert length(graph.edges) == 2
    assert Graph.goal(graph) == "Run tests"
  end

  test "expands chained edges" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        a [shape=box]
        b [shape=box]
        exit [shape=Msquare]
        start -> a -> b -> exit
      }
      """)

    assert length(graph.edges) == 3
    assert Enum.any?(graph.edges, &(&1.from == "start" && &1.to == "a"))
    assert Enum.any?(graph.edges, &(&1.from == "a" && &1.to == "b"))
    assert Enum.any?(graph.edges, &(&1.from == "b" && &1.to == "exit"))
  end

  test "builds adjacency indexes" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        a [shape=box]
        exit [shape=Msquare]
        start -> a -> exit
      }
      """)

    assert length(Graph.outgoing_edges(graph, "start")) == 1
    assert length(Graph.outgoing_edges(graph, "a")) == 1
    assert Enum.empty?(Graph.outgoing_edges(graph, "exit"))
    assert Enum.empty?(Graph.incoming_edges(graph, "start"))
    assert length(Graph.incoming_edges(graph, "a")) == 1
    assert length(Graph.incoming_edges(graph, "exit")) == 1
  end

  test "merges node defaults" do
    graph =
      build("""
      digraph G {
        node [shape=box, timeout="900s"]
        start [shape=Mdiamond]
        plan [label="Plan"]
        exit [shape=Msquare]
        start -> plan -> exit
      }
      """)

    plan = Graph.get_node(graph, "plan")
    assert plan.shape == "box"
    assert plan.timeout == 900_000
  end

  test "applies edge attributes to all edges in chain" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        a [shape=box]
        b [shape=box]
        exit [shape=Msquare]
        start -> a -> b -> exit [label="next"]
      }
      """)

    assert Enum.all?(graph.edges, &(&1.label == "next"))
  end

  test "creates implicit nodes from edge references" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        start -> middle -> exit
      }
      """)

    assert Graph.get_node(graph, "middle") != nil
  end

  test "branching with conditions" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        gate [shape=diamond]
        impl [shape=box]
        start -> gate
        gate -> exit [condition="outcome=success"]
        gate -> impl [condition="outcome!=success"]
        impl -> gate
      }
      """)

    gate_outgoing = Graph.outgoing_edges(graph, "gate")
    assert length(gate_outgoing) == 2
  end
end
