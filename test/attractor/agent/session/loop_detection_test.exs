defmodule Attractor.Agent.Session.LoopDetectionTest do
  use ExUnit.Case, async: true

  alias Attractor.Agent.Session.LoopDetection
  alias Attractor.Agent.Turn.AssistantTurn

  defp make_tool_call(name, args \\ %{}) do
    %{id: "tc_#{:rand.uniform(1000)}", name: name, arguments: args}
  end

  defp make_assistant_turn(tool_calls) do
    AssistantTurn.new(tool_calls: tool_calls)
  end

  test "returns false when history is too short" do
    history = [
      make_assistant_turn([make_tool_call("read_file", %{"path" => "a.txt"})])
    ]

    refute LoopDetection.detect_loop(history, 10)
  end

  test "detects single-call repeating pattern" do
    tc = make_tool_call("read_file", %{"path" => "a.txt"})
    history = for _i <- 1..10, do: make_assistant_turn([tc])

    assert LoopDetection.detect_loop(history, 10)
  end

  test "detects two-call repeating pattern" do
    tc1 = make_tool_call("read_file", %{"path" => "a.txt"})
    tc2 = make_tool_call("write_file", %{"path" => "b.txt"})

    history =
      List.flatten(for _i <- 1..5, do: [make_assistant_turn([tc1]), make_assistant_turn([tc2])])

    assert LoopDetection.detect_loop(history, 10)
  end

  test "returns false for non-repeating pattern" do
    history =
      for i <- 1..10 do
        make_assistant_turn([make_tool_call("read_file", %{"path" => "file_#{i}.txt"})])
      end

    refute LoopDetection.detect_loop(history, 10)
  end
end
