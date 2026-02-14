defmodule Attractor.Pipeline.StylesheetTest do
  use ExUnit.Case, async: true

  alias Attractor.Pipeline
  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Stylesheet
  alias Attractor.Pipeline.Stylesheet.Parser

  test "parses universal selector" do
    assert {:ok, [rule]} = Parser.parse("* { llm_model: claude-sonnet-4-5 }")
    assert rule.selector.type == :universal
    assert rule.declarations["llm_model"] == "claude-sonnet-4-5"
  end

  test "parses class selector" do
    assert {:ok, [rule]} = Parser.parse(".code { llm_model: claude-opus-4-6 }")
    assert rule.selector.type == :class
    assert rule.selector.value == "code"
  end

  test "parses id selector" do
    assert {:ok, [rule]} = Parser.parse("#review { reasoning_effort: high }")
    assert rule.selector.type == :id
    assert rule.selector.value == "review"
  end

  test "parses multiple rules" do
    source = """
    * { llm_model: claude-sonnet-4-5; llm_provider: anthropic }
    .code { llm_model: claude-opus-4-6 }
    #critical { reasoning_effort: high }
    """

    assert {:ok, rules} = Parser.parse(source)
    assert length(rules) == 3
  end

  test "applies stylesheet to graph nodes by specificity" do
    source = """
    digraph G {
      graph [model_stylesheet="* { llm_model: claude-sonnet-4-5; llm_provider: anthropic } .code { llm_model: claude-opus-4-6 } #critical { llm_model: gpt-5 }"]
      start [shape=Mdiamond]
      exit [shape=Msquare]
      plan [label="Plan"]
      impl [label="Implement", class="code"]
      critical [label="Critical"]
      start -> plan -> impl -> critical -> exit
    }
    """

    {:ok, graph} = Pipeline.parse(source)
    graph = Stylesheet.apply_stylesheet(graph)

    plan = Graph.get_node(graph, "plan")
    assert plan.llm_model == "claude-sonnet-4-5"
    assert plan.llm_provider == "anthropic"

    impl = Graph.get_node(graph, "impl")
    assert impl.llm_model == "claude-opus-4-6"

    critical = Graph.get_node(graph, "critical")
    assert critical.llm_model == "gpt-5"
  end

  test "explicit node attributes override stylesheet" do
    source = """
    digraph G {
      graph [model_stylesheet="* { llm_model: default-model }"]
      start [shape=Mdiamond]
      exit [shape=Msquare]
      custom [label="Custom", llm_model="my-special-model"]
      start -> custom -> exit
    }
    """

    {:ok, graph} = Pipeline.parse(source)
    graph = Stylesheet.apply_stylesheet(graph)

    custom = Graph.get_node(graph, "custom")
    assert custom.llm_model == "my-special-model"
  end
end
