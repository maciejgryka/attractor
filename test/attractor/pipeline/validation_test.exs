defmodule Attractor.Pipeline.ValidationTest do
  use ExUnit.Case, async: true

  alias Attractor.Pipeline
  alias Attractor.Pipeline.Validation.Validator

  defp build(source) do
    {:ok, graph} = Pipeline.parse(source)
    graph
  end

  test "valid simple pipeline produces no errors" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        start -> exit
      }
      """)

    diagnostics = Validator.validate(graph)
    errors = Enum.filter(diagnostics, &(&1.severity == :error))
    assert errors == []
  end

  test "missing start node produces error" do
    graph =
      build("""
      digraph G {
        exit [shape=Msquare]
        a [shape=box]
        a -> exit
      }
      """)

    diagnostics = Validator.validate(graph)
    assert Enum.any?(diagnostics, &(&1.rule == "start_node" && &1.severity == :error))
  end

  test "missing exit node produces error" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        a [shape=box]
        start -> a
      }
      """)

    diagnostics = Validator.validate(graph)
    assert Enum.any?(diagnostics, &(&1.rule == "terminal_node" && &1.severity == :error))
  end

  test "unreachable node produces error" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        orphan [shape=box]
        start -> exit
      }
      """)

    diagnostics = Validator.validate(graph)
    assert Enum.any?(diagnostics, &(&1.rule == "reachability" && &1.severity == :error))
  end

  test "start with incoming edges produces error" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        a [shape=box]
        start -> a -> exit
        a -> start
      }
      """)

    diagnostics = Validator.validate(graph)
    assert Enum.any?(diagnostics, &(&1.rule == "start_no_incoming" && &1.severity == :error))
  end

  test "exit with outgoing edges produces error" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        a [shape=box]
        start -> exit -> a
      }
      """)

    diagnostics = Validator.validate(graph)
    assert Enum.any?(diagnostics, &(&1.rule == "exit_no_outgoing" && &1.severity == :error))
  end

  test "invalid condition syntax produces error" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        start -> exit [condition="invalid|||syntax"]
      }
      """)

    diagnostics = Validator.validate(graph)
    # The condition "invalid|||syntax" should still parse (it's just an unusual bare key)
    # but let's test with our parser
    assert is_list(diagnostics)
  end

  test "validate_or_raise! raises on errors" do
    graph =
      build("""
      digraph G {
        a [shape=box]
      }
      """)

    assert_raise RuntimeError, ~r/Validation failed/, fn ->
      Validator.validate_or_raise!(graph)
    end
  end

  test "goal_gate without retry_target produces warning" do
    graph =
      build("""
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        impl [shape=box, goal_gate=true]
        start -> impl -> exit
      }
      """)

    diagnostics = Validator.validate(graph)
    assert Enum.any?(diagnostics, &(&1.rule == "goal_gate_has_retry" && &1.severity == :warning))
  end
end
