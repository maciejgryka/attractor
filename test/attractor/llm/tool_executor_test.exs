defmodule Attractor.LLM.ToolExecutorTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.{Tool, ToolCall, ToolExecutor, ToolResult}

  describe "execute_all_tools/2" do
    test "executes tools concurrently and returns results in order" do
      tool_map = %{
        "get_weather" => %Tool{
          name: "get_weather",
          description: "Get weather",
          parameters: %{},
          execute: fn args -> "72F in #{args["city"]}" end
        }
      }

      tool_calls = [
        %ToolCall{id: "call_1", name: "get_weather", arguments: %{"city" => "SF"}},
        %ToolCall{id: "call_2", name: "get_weather", arguments: %{"city" => "NYC"}}
      ]

      results = ToolExecutor.execute_all_tools(tool_map, tool_calls)

      assert length(results) == 2

      assert %ToolResult{tool_call_id: "call_1", content: "72F in SF", is_error: false} =
               Enum.at(results, 0)

      assert %ToolResult{tool_call_id: "call_2", content: "72F in NYC", is_error: false} =
               Enum.at(results, 1)
    end

    test "handles unknown tools gracefully" do
      tool_map = %{}

      tool_calls = [
        %ToolCall{id: "call_1", name: "nonexistent", arguments: %{}}
      ]

      results = ToolExecutor.execute_all_tools(tool_map, tool_calls)

      assert [%ToolResult{tool_call_id: "call_1", is_error: true}] = results
      assert String.contains?(hd(results).content, "Unknown tool")
    end

    test "handles tool execution errors" do
      tool_map = %{
        "failing_tool" => %Tool{
          name: "failing_tool",
          description: "Always fails",
          parameters: %{},
          execute: fn _args -> raise "Boom!" end
        }
      }

      tool_calls = [
        %ToolCall{id: "call_1", name: "failing_tool", arguments: %{}}
      ]

      results = ToolExecutor.execute_all_tools(tool_map, tool_calls)

      assert [%ToolResult{tool_call_id: "call_1", is_error: true}] = results
      assert String.contains?(hd(results).content, "Boom!")
    end

    test "partial failures don't abort the batch" do
      tool_map = %{
        "good_tool" => %Tool{
          name: "good_tool",
          description: "Works",
          parameters: %{},
          execute: fn _args -> "success" end
        },
        "bad_tool" => %Tool{
          name: "bad_tool",
          description: "Fails",
          parameters: %{},
          execute: fn _args -> raise "Error!" end
        }
      }

      tool_calls = [
        %ToolCall{id: "call_1", name: "good_tool", arguments: %{}},
        %ToolCall{id: "call_2", name: "bad_tool", arguments: %{}}
      ]

      results = ToolExecutor.execute_all_tools(tool_map, tool_calls)

      assert length(results) == 2
      assert Enum.at(results, 0).is_error == false
      assert Enum.at(results, 1).is_error == true
    end
  end
end
