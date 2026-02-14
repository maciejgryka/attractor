defmodule Attractor.LLM.MessageTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.{Message, ContentPart}

  describe "convenience constructors" do
    test "system/1 creates a system message" do
      msg = Message.system("You are helpful.")
      assert msg.role == :system
      assert [%ContentPart{kind: :text, text: "You are helpful."}] = msg.content
    end

    test "user/1 creates a user message" do
      msg = Message.user("Hello")
      assert msg.role == :user
      assert [%ContentPart{kind: :text, text: "Hello"}] = msg.content
    end

    test "assistant/1 creates an assistant message" do
      msg = Message.assistant("Hi there")
      assert msg.role == :assistant
      assert [%ContentPart{kind: :text, text: "Hi there"}] = msg.content
    end

    test "tool_result/3 creates a tool result message" do
      msg = Message.tool_result("call_123", "72F and sunny")
      assert msg.role == :tool
      assert msg.tool_call_id == "call_123"
      assert [%ContentPart{kind: :tool_result}] = msg.content
    end

    test "tool_result with error flag" do
      msg = Message.tool_result("call_123", "Something went wrong", true)
      assert msg.role == :tool
      [part] = msg.content
      assert part.tool_result.is_error == true
    end
  end

  describe "text/1" do
    test "concatenates text from all text content parts" do
      msg = %Message{
        role: :assistant,
        content: [
          ContentPart.text("Hello "),
          ContentPart.text("world")
        ]
      }

      assert Message.text(msg) == "Hello world"
    end

    test "returns empty string when no text parts" do
      msg = %Message{
        role: :assistant,
        content: [ContentPart.tool_call("id", "name", %{})]
      }

      assert Message.text(msg) == ""
    end

    test "ignores non-text content parts" do
      msg = %Message{
        role: :assistant,
        content: [
          ContentPart.text("Answer: "),
          ContentPart.tool_call("call_1", "get_weather", %{}),
          ContentPart.text("42")
        ]
      }

      assert Message.text(msg) == "Answer: 42"
    end
  end
end
