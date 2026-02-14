defmodule Attractor.LLM.Provider.Anthropic.CacheInjectorTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.Provider.Anthropic.CacheInjector

  @cache_control %{"type" => "ephemeral"}

  describe "inject/1" do
    test "injects cache_control on last system block" do
      body = %{
        "system" => [
          %{"type" => "text", "text" => "First system block"},
          %{"type" => "text", "text" => "Second system block"}
        ],
        "messages" => []
      }

      result = CacheInjector.inject(body)

      [first, second] = result["system"]
      refute Map.has_key?(first, "cache_control")
      assert second["cache_control"] == @cache_control
    end

    test "converts string system to list with cache_control" do
      body = %{
        "system" => "You are helpful.",
        "messages" => []
      }

      result = CacheInjector.inject(body)

      assert [
               %{
                 "type" => "text",
                 "text" => "You are helpful.",
                 "cache_control" => @cache_control
               }
             ] =
               result["system"]
    end

    test "injects cache_control on last tool definition" do
      body = %{
        "tools" => [
          %{"name" => "tool_a", "description" => "A"},
          %{"name" => "tool_b", "description" => "B"}
        ],
        "messages" => []
      }

      result = CacheInjector.inject(body)

      [first, second] = result["tools"]
      refute Map.has_key?(first, "cache_control")
      assert second["cache_control"] == @cache_control
    end

    test "injects cache_control on last user message content block" do
      body = %{
        "messages" => [
          %{"role" => "user", "content" => [%{"type" => "text", "text" => "First question"}]},
          %{"role" => "assistant", "content" => [%{"type" => "text", "text" => "Answer"}]},
          %{
            "role" => "user",
            "content" => [
              %{"type" => "text", "text" => "Part 1"},
              %{"type" => "text", "text" => "Part 2"}
            ]
          }
        ]
      }

      result = CacheInjector.inject(body)

      last_user = Enum.at(result["messages"], 2)
      [part1, part2] = last_user["content"]
      refute Map.has_key?(part1, "cache_control")
      assert part2["cache_control"] == @cache_control
    end

    test "handles body with no system, tools, or user messages" do
      body = %{"messages" => []}
      result = CacheInjector.inject(body)
      assert result == body
    end
  end
end
