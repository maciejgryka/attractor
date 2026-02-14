defmodule Attractor.Pipeline.ConditionTest do
  use ExUnit.Case, async: true

  alias Attractor.Pipeline.Condition
  alias Attractor.Pipeline.Condition.Parser
  alias Attractor.Pipeline.State.{Context, Outcome}

  describe "Parser" do
    test "parses simple equality" do
      assert {:ok, [clause]} = Parser.parse("outcome=success")
      assert clause.key == "outcome"
      assert clause.op == :eq
      assert clause.value == "success"
    end

    test "parses inequality" do
      assert {:ok, [clause]} = Parser.parse("outcome!=success")
      assert clause.key == "outcome"
      assert clause.op == :neq
      assert clause.value == "success"
    end

    test "parses AND conjunction" do
      assert {:ok, clauses} = Parser.parse("outcome=success && context.x=true")
      assert length(clauses) == 2
    end

    test "empty condition returns empty list" do
      assert {:ok, []} = Parser.parse("")
    end
  end

  describe "Evaluator" do
    test "evaluates outcome=success" do
      outcome = Outcome.success()
      context = Context.new()
      assert Condition.evaluate("outcome=success", outcome, context) == true
    end

    test "evaluates outcome=fail" do
      outcome = Outcome.fail("error")
      context = Context.new()
      assert Condition.evaluate("outcome=fail", outcome, context) == true
    end

    test "evaluates outcome!=success" do
      outcome = Outcome.fail("error")
      context = Context.new()
      assert Condition.evaluate("outcome!=success", outcome, context) == true
    end

    test "evaluates context variable" do
      outcome = Outcome.success()
      context = Context.new() |> Context.set("tests_passed", "true")
      assert Condition.evaluate("context.tests_passed=true", outcome, context) == true
    end

    test "missing context variable equals empty string" do
      outcome = Outcome.success()
      context = Context.new()
      assert Condition.evaluate("context.missing=", outcome, context) == true
      assert Condition.evaluate("context.missing=something", outcome, context) == false
    end

    test "AND conjunction requires all clauses" do
      outcome = Outcome.success()
      context = Context.new() |> Context.set("x", "true")

      assert Condition.evaluate("outcome=success && context.x=true", outcome, context) == true
      assert Condition.evaluate("outcome=fail && context.x=true", outcome, context) == false
    end

    test "empty condition always true" do
      outcome = Outcome.success()
      context = Context.new()
      assert Condition.evaluate("", outcome, context) == true
    end
  end
end
