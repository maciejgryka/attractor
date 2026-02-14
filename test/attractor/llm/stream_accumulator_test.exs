defmodule Attractor.LLM.StreamAccumulatorTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.{FinishReason, StreamAccumulator, StreamEvent, Usage}

  describe "process/2 and response/1" do
    test "accumulates text deltas" do
      acc = %StreamAccumulator{}

      acc = StreamAccumulator.process(acc, %StreamEvent{type: :stream_start})
      acc = StreamAccumulator.process(acc, %StreamEvent{type: :text_start, text_id: "0"})

      acc =
        StreamAccumulator.process(acc, %StreamEvent{
          type: :text_delta,
          delta: "Hello ",
          text_id: "0"
        })

      acc =
        StreamAccumulator.process(acc, %StreamEvent{
          type: :text_delta,
          delta: "world",
          text_id: "0"
        })

      acc = StreamAccumulator.process(acc, %StreamEvent{type: :text_end, text_id: "0"})

      acc =
        StreamAccumulator.process(acc, %StreamEvent{
          type: :finish,
          finish_reason: FinishReason.new(:stop),
          usage: %Usage{input_tokens: 5, output_tokens: 10, total_tokens: 15}
        })

      response = StreamAccumulator.response(acc)
      assert Attractor.LLM.Response.text(response) == "Hello world"
      assert response.finish_reason.reason == :stop
      assert response.usage.total_tokens == 15
    end

    test "accumulates reasoning deltas" do
      acc = %StreamAccumulator{}

      acc = StreamAccumulator.process(acc, %StreamEvent{type: :reasoning_start})

      acc =
        StreamAccumulator.process(acc, %StreamEvent{
          type: :reasoning_delta,
          reasoning_delta: "Step 1. "
        })

      acc =
        StreamAccumulator.process(acc, %StreamEvent{
          type: :reasoning_delta,
          reasoning_delta: "Step 2."
        })

      acc = StreamAccumulator.process(acc, %StreamEvent{type: :reasoning_end})

      acc =
        StreamAccumulator.process(acc, %StreamEvent{
          type: :finish,
          finish_reason: FinishReason.new(:stop)
        })

      response = StreamAccumulator.response(acc)
      assert Attractor.LLM.Response.reasoning(response) == "Step 1. Step 2."
    end

    test "accumulates tool calls" do
      acc = %StreamAccumulator{}

      tc_start = %{id: "call_1", name: "get_weather", arguments: %{}, raw_arguments: ""}

      acc =
        StreamAccumulator.process(acc, %StreamEvent{type: :tool_call_start, tool_call: tc_start})

      tc_end = %{id: "call_1", name: "get_weather", arguments: %{"city" => "SF"}}

      acc = StreamAccumulator.process(acc, %StreamEvent{type: :tool_call_end, tool_call: tc_end})

      acc =
        StreamAccumulator.process(acc, %StreamEvent{
          type: :finish,
          finish_reason: FinishReason.new(:tool_calls)
        })

      response = StreamAccumulator.response(acc)
      tool_calls = Attractor.LLM.Response.tool_calls(response)
      assert length(tool_calls) == 1
    end
  end
end
