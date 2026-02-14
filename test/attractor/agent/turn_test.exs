defmodule Attractor.Agent.TurnTest do
  use ExUnit.Case, async: true

  alias Attractor.Agent.Turn
  alias Attractor.Agent.Turn.{UserTurn, AssistantTurn, ToolResultsTurn, SystemTurn, SteeringTurn}

  test "UserTurn.new/1 sets content and timestamp" do
    turn = UserTurn.new("hello")
    assert turn.content == "hello"
    assert %DateTime{} = turn.timestamp
  end

  test "AssistantTurn.new/1 defaults" do
    turn = AssistantTurn.new()
    assert turn.content == nil
    assert turn.tool_calls == []
    assert turn.reasoning == nil
    assert turn.usage == nil
    assert %DateTime{} = turn.timestamp
  end

  test "AssistantTurn.new/1 with attrs" do
    turn = AssistantTurn.new(content: "response", tool_calls: [%{id: "1", name: "test"}])
    assert turn.content == "response"
    assert length(turn.tool_calls) == 1
  end

  test "ToolResultsTurn.new/1 wraps results" do
    results = [%{tool_call_id: "1", content: "ok", is_error: false}]
    turn = ToolResultsTurn.new(results)
    assert turn.results == results
  end

  test "SystemTurn.new/1 sets content" do
    turn = SystemTurn.new("system message")
    assert turn.content == "system message"
  end

  test "SteeringTurn.new/1 sets content" do
    turn = SteeringTurn.new("steer this way")
    assert turn.content == "steer this way"
  end

  test "Turn.type/1 returns correct type for each turn" do
    assert Turn.type(UserTurn.new("x")) == :user
    assert Turn.type(AssistantTurn.new()) == :assistant
    assert Turn.type(ToolResultsTurn.new([])) == :tool_results
    assert Turn.type(SystemTurn.new("x")) == :system
    assert Turn.type(SteeringTurn.new("x")) == :steering
  end
end
