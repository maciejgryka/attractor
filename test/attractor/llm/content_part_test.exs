defmodule Attractor.LLM.ContentPartTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.ContentPart

  describe "constructors" do
    test "text/1" do
      part = ContentPart.text("hello")
      assert part.kind == :text
      assert part.text == "hello"
    end

    test "image_url/2" do
      part = ContentPart.image_url("https://example.com/img.png")
      assert part.kind == :image
      assert part.image.url == "https://example.com/img.png"
    end

    test "image_data/3" do
      data = <<0, 1, 2, 3>>
      part = ContentPart.image_data(data, "image/jpeg")
      assert part.kind == :image
      assert part.image.data == data
      assert part.image.media_type == "image/jpeg"
    end

    test "tool_call/4" do
      part = ContentPart.tool_call("call_1", "get_weather", %{"city" => "SF"})
      assert part.kind == :tool_call
      assert part.tool_call.id == "call_1"
      assert part.tool_call.name == "get_weather"
      assert part.tool_call.arguments == %{"city" => "SF"}
    end

    test "tool_result/3" do
      part = ContentPart.tool_result("call_1", "72F and sunny")
      assert part.kind == :tool_result
      assert part.tool_result.tool_call_id == "call_1"
      assert part.tool_result.content == "72F and sunny"
      assert part.tool_result.is_error == false
    end

    test "thinking/2" do
      part = ContentPart.thinking("Let me think...", "sig_abc")
      assert part.kind == :thinking
      assert part.thinking.text == "Let me think..."
      assert part.thinking.signature == "sig_abc"
      assert part.thinking.redacted == false
    end

    test "redacted_thinking/1" do
      part = ContentPart.redacted_thinking("opaque_data")
      assert part.kind == :redacted_thinking
      assert part.thinking.redacted == true
    end
  end
end
