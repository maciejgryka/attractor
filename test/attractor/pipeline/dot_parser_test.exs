defmodule Attractor.Pipeline.DOT.ParserTest do
  use ExUnit.Case, async: true

  alias Attractor.Pipeline.DOT.{AST, CommentStripper, Parser}

  describe "CommentStripper" do
    test "strips line comments" do
      source = """
      digraph G {
        // This is a comment
        start [shape=Mdiamond]
      }
      """

      stripped = CommentStripper.strip(source)
      refute String.contains?(stripped, "This is a comment")
      assert String.contains?(stripped, "start [shape=Mdiamond]")
    end

    test "strips block comments" do
      source = """
      digraph G {
        /* block
           comment */
        start [shape=Mdiamond]
      }
      """

      stripped = CommentStripper.strip(source)
      refute String.contains?(stripped, "block")
      assert String.contains?(stripped, "start [shape=Mdiamond]")
    end

    test "preserves strings with // inside" do
      source = ~s(digraph G { node [label="http://example.com"] })
      stripped = CommentStripper.strip(source)
      assert String.contains?(stripped, "http://example.com")
    end
  end

  describe "Parser.parse/1" do
    test "parses simple linear pipeline" do
      source = """
      digraph Simple {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        start -> exit
      }
      """

      assert {:ok, %AST.Graph{name: "Simple"} = ast} = Parser.parse(source)
      assert length(ast.statements) == 3
    end

    test "parses graph-level attributes" do
      source = """
      digraph G {
        graph [goal="Run tests", label="Test Pipeline"]
        start [shape=Mdiamond]
        exit [shape=Msquare]
        start -> exit
      }
      """

      assert {:ok, %AST.Graph{}} = Parser.parse(source)
    end

    test "parses node attributes" do
      source = """
      digraph G {
        start [shape=Mdiamond, label="Start"]
        plan [shape=box, prompt="Plan the implementation", timeout="900s"]
        exit [shape=Msquare]
        start -> plan -> exit
      }
      """

      assert {:ok, %AST.Graph{} = ast} = Parser.parse(source)

      plan_stmt =
        Enum.find(ast.statements, fn
          %AST.NodeStmt{id: "plan"} -> true
          _ -> false
        end)

      assert plan_stmt.attrs["prompt"] == "Plan the implementation"
      assert plan_stmt.attrs["timeout"] == "900s"
    end

    test "parses chained edges" do
      source = """
      digraph G {
        start [shape=Mdiamond]
        a [shape=box]
        b [shape=box]
        exit [shape=Msquare]
        start -> a -> b -> exit [label="next"]
      }
      """

      assert {:ok, %AST.Graph{} = ast} = Parser.parse(source)

      edge_stmts =
        Enum.filter(ast.statements, fn
          %AST.EdgeStmt{} -> true
          _ -> false
        end)

      assert length(edge_stmts) == 1
      edge = hd(edge_stmts)
      assert edge.node_ids == ["start", "a", "b", "exit"]
      assert edge.attrs["label"] == "next"
    end

    test "parses edge conditions" do
      source = """
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        gate [shape=diamond]
        gate -> exit [condition="outcome=success"]
        gate -> start [condition="outcome!=success"]
      }
      """

      assert {:ok, %AST.Graph{}} = Parser.parse(source)
    end

    test "parses node and edge defaults" do
      source = """
      digraph G {
        node [shape=box, timeout="900s"]
        edge [weight=0]
        start [shape=Mdiamond]
        exit [shape=Msquare]
        start -> exit
      }
      """

      assert {:ok, %AST.Graph{} = ast} = Parser.parse(source)

      node_defaults =
        Enum.find(ast.statements, fn
          %AST.NodeDefaults{} -> true
          _ -> false
        end)

      assert node_defaults.attrs["shape"] == "box"
    end

    test "parses subgraph" do
      source = """
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]

        subgraph cluster_loop {
          label = "Loop A"
          plan [label="Plan"]
          implement [label="Implement"]
        }

        start -> plan -> implement -> exit
      }
      """

      assert {:ok, %AST.Graph{}} = Parser.parse(source)
    end

    test "parses top-level graph attribute declarations" do
      source = """
      digraph G {
        rankdir=LR
        start [shape=Mdiamond]
        exit [shape=Msquare]
        start -> exit
      }
      """

      assert {:ok, %AST.Graph{} = ast} = Parser.parse(source)

      decl =
        Enum.find(ast.statements, fn
          %AST.GraphAttrDecl{key: "rankdir"} -> true
          _ -> false
        end)

      assert decl.value == "LR"
    end

    test "parses boolean and integer attribute values" do
      source = """
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        impl [shape=box, goal_gate=true, max_retries=3]
        start -> impl -> exit
      }
      """

      assert {:ok, %AST.Graph{} = ast} = Parser.parse(source)

      impl_stmt =
        Enum.find(ast.statements, fn
          %AST.NodeStmt{id: "impl"} -> true
          _ -> false
        end)

      assert impl_stmt.attrs["goal_gate"] == "true"
      assert impl_stmt.attrs["max_retries"] == "3"
    end

    test "parses multi-line node attributes" do
      source = """
      digraph G {
        start [shape=Mdiamond]
        exit [shape=Msquare]
        review_gate [
          shape=hexagon,
          label="Review Changes",
          type="wait.human"
        ]
        start -> review_gate -> exit
      }
      """

      assert {:ok, %AST.Graph{} = ast} = Parser.parse(source)

      gate =
        Enum.find(ast.statements, fn
          %AST.NodeStmt{id: "review_gate"} -> true
          _ -> false
        end)

      assert gate.attrs["shape"] == "hexagon"
      assert gate.attrs["label"] == "Review Changes"
      assert gate.attrs["type"] == "wait.human"
    end
  end
end
