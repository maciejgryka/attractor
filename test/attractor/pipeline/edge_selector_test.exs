defmodule Attractor.Pipeline.Engine.EdgeSelectorTest do
  use ExUnit.Case, async: true

  alias Attractor.Pipeline
  alias Attractor.Pipeline.Engine.EdgeSelector
  alias Attractor.Pipeline.State.{Context, Outcome}

  defp build(source) do
    {:ok, graph} = Pipeline.parse(source)
    graph
  end

  test "condition match wins over weight" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        gate [shape=diamond]
        fix [shape=box]
        gate -> exit [condition="outcome=success", weight=0]
        gate -> fix [weight=100]
      }
      """)

    outcome = Outcome.success()
    context = Context.new() |> Context.set("outcome", "success")

    edge = EdgeSelector.select_edge(graph, "gate", outcome, context)
    assert edge.to == "exit"
  end

  test "weight breaks ties for unconditional edges" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        a [shape=box]
        b [shape=box]
        exit [shape=Msquare]
        start -> a [weight=10]
        start -> b [weight=5]
      }
      """)

    outcome = Outcome.success()
    context = Context.new()

    edge = EdgeSelector.select_edge(graph, "start", outcome, context)
    assert edge.to == "a"
  end

  test "lexical tiebreak as final fallback" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        apple [shape=box]
        banana [shape=box]
        exit [shape=Msquare]
        start -> banana [weight=0]
        start -> apple [weight=0]
      }
      """)

    outcome = Outcome.success()
    context = Context.new()

    edge = EdgeSelector.select_edge(graph, "start", outcome, context)
    assert edge.to == "apple"
  end

  test "preferred label match" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        yes_path [shape=box]
        no_path [shape=box]
        exit [shape=Msquare]
        start -> yes_path [label="Yes"]
        start -> no_path [label="No"]
      }
      """)

    outcome = Outcome.success(preferred_label: "Yes")
    context = Context.new()

    edge = EdgeSelector.select_edge(graph, "start", outcome, context)
    assert edge.to == "yes_path"
  end

  test "suggested_next_ids match" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        a [shape=box]
        b [shape=box]
        exit [shape=Msquare]
        start -> a
        start -> b
      }
      """)

    outcome = Outcome.success(suggested_next_ids: ["b"])
    context = Context.new()

    edge = EdgeSelector.select_edge(graph, "start", outcome, context)
    assert edge.to == "b"
  end

  test "returns nil for node with no outgoing edges" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        start -> exit
      }
      """)

    outcome = Outcome.success()
    context = Context.new()

    assert EdgeSelector.select_edge(graph, "exit", outcome, context) == nil
  end
end
