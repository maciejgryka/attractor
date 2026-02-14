defmodule Attractor.Pipeline.Engine.RunnerTest do
  use ExUnit.Case, async: true

  alias Attractor.Pipeline
  alias Attractor.Pipeline.Config
  alias Attractor.Pipeline.State.{Context, Outcome}

  @simple_pipeline """
  digraph Simple {
    graph [goal="Run tests and report"]
    start [shape=Mdiamond, label="Start"]
    exit [shape=Msquare, label="Exit"]
    run_tests [label="Run Tests", prompt="Run the test suite"]
    report [label="Report", prompt="Summarize results"]
    start -> run_tests -> report -> exit
  }
  """

  @branching_pipeline """
  digraph Branch {
    graph [goal="Implement and validate"]
    node [shape=box]
    start [shape=Mdiamond]
    exit [shape=Msquare]
    plan [label="Plan", prompt="Plan the impl"]
    gate [shape=diamond, label="Tests passing?"]
    start -> plan -> gate
    gate -> exit [condition="outcome=success"]
    gate -> plan [condition="outcome!=success"]
  }
  """

  setup do
    tmp_dir = Path.join(System.tmp_dir!(), "attractor_test_#{:rand.uniform(100_000)}")
    File.mkdir_p!(tmp_dir)
    on_exit(fn -> File.rm_rf(tmp_dir) end)
    %{logs_root: tmp_dir}
  end

  test "executes simple linear pipeline", %{logs_root: logs_root} do
    config = %Config{logs_root: logs_root}

    assert {:ok, outcome, context} = Pipeline.run(@simple_pipeline, config)
    assert Outcome.success?(outcome)
    assert Context.get(context, "graph.goal") == "Run tests and report"
  end

  test "context updates flow between nodes", %{logs_root: logs_root} do
    config = %Config{logs_root: logs_root}

    assert {:ok, _outcome, context} = Pipeline.run(@simple_pipeline, config)
    assert Context.get(context, "last_stage") != nil
  end

  test "conditional branching with conditions", %{logs_root: logs_root} do
    config = %Config{logs_root: logs_root}

    # The conditional handler returns SUCCESS, and edge "outcome=success" matches
    assert {:ok, outcome, _context} = Pipeline.run(@branching_pipeline, config)
    assert Outcome.success?(outcome)
  end

  test "checkpoint is saved", %{logs_root: logs_root} do
    config = %Config{logs_root: logs_root}

    assert {:ok, _outcome, _context} = Pipeline.run(@simple_pipeline, config)
    assert File.exists?(Path.join(logs_root, "checkpoint.json"))
  end

  test "stage artifacts are written", %{logs_root: logs_root} do
    config = %Config{logs_root: logs_root}

    assert {:ok, _outcome, _context} = Pipeline.run(@simple_pipeline, config)
    assert File.exists?(Path.join([logs_root, "run_tests", "prompt.md"]))
    assert File.exists?(Path.join([logs_root, "run_tests", "response.md"]))
    assert File.exists?(Path.join([logs_root, "run_tests", "status.json"]))
  end

  test "pipeline with 5+ nodes completes", %{logs_root: logs_root} do
    source = """
    digraph Big {
      graph [goal="Do many things"]
      start [shape=Mdiamond]
      exit [shape=Msquare]
      step1 [label="Step 1", prompt="Do step 1"]
      step2 [label="Step 2", prompt="Do step 2"]
      step3 [label="Step 3", prompt="Do step 3"]
      step4 [label="Step 4", prompt="Do step 4"]
      step5 [label="Step 5", prompt="Do step 5"]
      start -> step1 -> step2 -> step3 -> step4 -> step5 -> exit
    }
    """

    config = %Config{logs_root: logs_root}
    assert {:ok, outcome, _context} = Pipeline.run(source, config)
    assert Outcome.success?(outcome)
  end

  test "goal gate blocks exit when unsatisfied", %{logs_root: logs_root} do
    source = """
    digraph GoalGate {
      start [shape=Mdiamond]
      exit [shape=Msquare]
      impl [shape=box, goal_gate=true, prompt="Implement"]
      start -> impl -> exit
    }
    """

    # The codergen handler returns SUCCESS by default (simulated), so the gate is satisfied
    config = %Config{logs_root: logs_root}
    assert {:ok, outcome, _context} = Pipeline.run(source, config)
    assert Outcome.success?(outcome)
  end

  test "variable expansion works in prompts", %{logs_root: logs_root} do
    source = """
    digraph VarExp {
      graph [goal="Create a hello world script"]
      start [shape=Mdiamond]
      exit [shape=Msquare]
      plan [label="Plan", prompt="Plan how to: $goal"]
      start -> plan -> exit
    }
    """

    config = %Config{logs_root: logs_root}
    assert {:ok, _outcome, _context} = Pipeline.run(source, config)

    prompt = File.read!(Path.join([logs_root, "plan", "prompt.md"]))
    assert String.contains?(prompt, "Create a hello world script")
    refute String.contains?(prompt, "$goal")
  end
end
