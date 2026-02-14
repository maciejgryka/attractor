defmodule Attractor.Pipeline.IntegrationTest do
  use ExUnit.Case, async: true

  alias Attractor.Pipeline
  alias Attractor.Pipeline.Config
  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.State.{Checkpoint, Context, Outcome}

  setup do
    tmp_dir = Path.join(System.tmp_dir!(), "attractor_int_#{:rand.uniform(100_000)}")
    File.mkdir_p!(tmp_dir)
    on_exit(fn -> File.rm_rf(tmp_dir) end)
    %{logs_root: tmp_dir}
  end

  @spec_smoke_test """
  digraph test_pipeline {
    graph [goal="Create a hello world Python script"]

    start       [shape=Mdiamond]
    plan        [shape=box, prompt="Plan how to create a hello world script for: $goal"]
    implement   [shape=box, prompt="Write the code based on the plan", goal_gate=true]
    review      [shape=box, prompt="Review the code for correctness"]
    done        [shape=Msquare]

    start -> plan
    plan -> implement
    implement -> review [condition="outcome=success"]
    implement -> plan   [condition="outcome=fail", label="Retry"]
    review -> done      [condition="outcome=success"]
    review -> implement [condition="outcome=fail", label="Fix"]
  }
  """

  test "parse produces correct graph structure" do
    {:ok, graph} = Pipeline.parse(@spec_smoke_test)
    assert Graph.goal(graph) == "Create a hello world Python script"
    assert map_size(graph.nodes) == 5
    assert length(graph.edges) == 6
  end

  test "validate produces no errors for smoke test pipeline" do
    {:ok, graph} = Pipeline.parse(@spec_smoke_test)
    diagnostics = Pipeline.validate(graph)
    errors = Enum.filter(diagnostics, &(&1.severity == :error))
    assert errors == []
  end

  test "full end-to-end execution of smoke test", %{logs_root: logs_root} do
    config = %Config{logs_root: logs_root}
    assert {:ok, outcome, context} = Pipeline.run(@spec_smoke_test, config)
    assert Outcome.success?(outcome)
    assert Context.get(context, "graph.goal") == "Create a hello world Python script"

    # Verify artifacts exist for executed stages
    assert File.exists?(Path.join([logs_root, "plan", "prompt.md"]))
    assert File.exists?(Path.join([logs_root, "plan", "response.md"]))
    assert File.exists?(Path.join([logs_root, "plan", "status.json"]))
    assert File.exists?(Path.join([logs_root, "implement", "prompt.md"]))
    assert File.exists?(Path.join([logs_root, "review", "prompt.md"]))

    # Verify checkpoint
    assert File.exists?(Path.join(logs_root, "checkpoint.json"))
    {:ok, checkpoint} = Checkpoint.load(Path.join(logs_root, "checkpoint.json"))
    assert "plan" in checkpoint.completed_nodes
    assert "implement" in checkpoint.completed_nodes
    assert "review" in checkpoint.completed_nodes
  end

  test "variable expansion replaces $goal in prompts", %{logs_root: logs_root} do
    config = %Config{logs_root: logs_root}
    assert {:ok, _outcome, _context} = Pipeline.run(@spec_smoke_test, config)

    prompt = File.read!(Path.join([logs_root, "plan", "prompt.md"]))
    assert String.contains?(prompt, "Create a hello world Python script")
    refute String.contains?(prompt, "$goal")
  end

  test "prepare applies transforms and validates" do
    {:ok, graph, diagnostics} = Pipeline.prepare(@spec_smoke_test)

    # Variable expansion should have been applied
    plan = Graph.get_node(graph, "plan")
    assert String.contains?(plan.prompt, "Create a hello world Python script")

    errors = Enum.filter(diagnostics, &(&1.severity == :error))
    assert errors == []
  end

  test "custom handler registration and execution", %{logs_root: logs_root} do
    defmodule TestHandler do
      @behaviour Attractor.Pipeline.Handler

      @impl true
      def execute(_node, context, _graph, _logs_root) do
        {Attractor.Pipeline.State.Outcome.success(
           context_updates: %{"custom_ran" => "true"},
           notes: "Custom handler executed"
         ), context}
      end
    end

    source = """
    digraph G {
      start [shape=Mdiamond]
      exit [shape=Msquare]
      custom [type="my_custom", label="Custom Step"]
      start -> custom -> exit
    }
    """

    config = %Config{
      logs_root: logs_root,
      handler_overrides: %{"my_custom" => TestHandler}
    }

    assert {:ok, outcome, context} = Pipeline.run(source, config)
    assert Outcome.success?(outcome)
    assert Context.get(context, "custom_ran") == "true"
  end

  test "pipeline with human gate (auto-approve interviewer)", %{logs_root: logs_root} do
    source = """
    digraph Review {
      start [shape=Mdiamond]
      exit [shape=Msquare]
      review_gate [shape=hexagon, label="Review Changes"]
      ship_it [shape=box, prompt="Ship it"]
      start -> review_gate
      review_gate -> ship_it [label="[A] Approve"]
      review_gate -> exit [label="[R] Reject"]
      ship_it -> exit
    }
    """

    config = %Config{
      logs_root: logs_root,
      interviewer: Attractor.Pipeline.Interviewer.AutoApprove
    }

    assert {:ok, outcome, _context} = Pipeline.run(source, config)
    assert Outcome.success?(outcome)
  end

  test "conditional handler routes based on edge conditions", %{logs_root: logs_root} do
    source = """
    digraph Cond {
      start [shape=Mdiamond]
      exit [shape=Msquare]
      gate [shape=diamond, label="Check"]
      success_path [shape=box, prompt="Success path"]
      start -> gate
      gate -> success_path [condition="outcome=success"]
      gate -> exit [condition="outcome!=success"]
      success_path -> exit
    }
    """

    config = %Config{logs_root: logs_root}
    assert {:ok, outcome, _context} = Pipeline.run(source, config)
    assert Outcome.success?(outcome)
  end

  test "10+ node pipeline completes", %{logs_root: logs_root} do
    source = """
    digraph Large {
      graph [goal="Large pipeline test"]
      start [shape=Mdiamond]
      exit [shape=Msquare]
      s1 [prompt="Step 1"]
      s2 [prompt="Step 2"]
      s3 [prompt="Step 3"]
      s4 [prompt="Step 4"]
      s5 [prompt="Step 5"]
      s6 [prompt="Step 6"]
      s7 [prompt="Step 7"]
      s8 [prompt="Step 8"]
      s9 [prompt="Step 9"]
      s10 [prompt="Step 10"]
      start -> s1 -> s2 -> s3 -> s4 -> s5 -> s6 -> s7 -> s8 -> s9 -> s10 -> exit
    }
    """

    config = %Config{logs_root: logs_root}
    assert {:ok, outcome, _context} = Pipeline.run(source, config)
    assert Outcome.success?(outcome)
  end

  test "context updates from one node visible to next", %{logs_root: logs_root} do
    config = %Config{logs_root: logs_root}

    source = """
    digraph G {
      start [shape=Mdiamond]
      exit [shape=Msquare]
      step1 [prompt="First step"]
      step2 [prompt="Second step"]
      start -> step1 -> step2 -> exit
    }
    """

    assert {:ok, _outcome, context} = Pipeline.run(source, config)
    # The codergen handler sets last_stage
    assert Context.get(context, "last_stage") == "step2"
  end

  test "graph query: find start and exit nodes" do
    {:ok, graph} = Pipeline.parse(@spec_smoke_test)

    {:ok, start_node} = Attractor.Pipeline.Graph.Query.find_start_node(graph)
    assert start_node.id == "start"
    assert start_node.shape == "Mdiamond"

    exit_nodes = Attractor.Pipeline.Graph.Query.find_exit_nodes(graph)
    assert length(exit_nodes) == 1
    assert hd(exit_nodes).id == "done"
  end

  test "graph query: reachability" do
    {:ok, graph} = Pipeline.parse(@spec_smoke_test)
    reachable = Attractor.Pipeline.Graph.Query.reachable_from(graph, "start")
    assert MapSet.member?(reachable, "plan")
    assert MapSet.member?(reachable, "implement")
    assert MapSet.member?(reachable, "review")
    assert MapSet.member?(reachable, "done")
  end
end
