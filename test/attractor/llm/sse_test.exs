defmodule Attractor.LLM.Provider.Util.SSETest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.Provider.Util.SSE

  describe "parse_chunk/2" do
    test "parses a complete SSE event" do
      chunk = "event: message_start\ndata: {\"type\":\"message_start\"}\n\n"
      {events, leftover} = SSE.parse_chunk(chunk)

      assert [{event_type, data}] = events
      assert event_type == "message_start"
      assert data == "{\"type\":\"message_start\"}"
      assert leftover == ""
    end

    test "handles multiple events in one chunk" do
      chunk = "event: start\ndata: {\"a\":1}\n\nevent: delta\ndata: {\"b\":2}\n\n"
      {events, leftover} = SSE.parse_chunk(chunk)

      assert length(events) == 2
      assert leftover == ""
    end

    test "handles incomplete events (returns leftover)" do
      chunk = "event: start\ndata: {\"a\":1}"
      {events, leftover} = SSE.parse_chunk(chunk)

      assert events == []
      assert leftover == "event: start\ndata: {\"a\":1}"
    end

    test "handles buffer from previous chunk" do
      buffer = "event: start\ndata: {\"a\":1}"
      chunk = "\n\n"
      {events, leftover} = SSE.parse_chunk(chunk, buffer)

      assert [{event_type, _data}] = events
      assert event_type == "start"
      assert leftover == ""
    end

    test "skips comment lines" do
      chunk = ": this is a comment\ndata: {\"test\":true}\n\n"
      {events, _leftover} = SSE.parse_chunk(chunk)

      assert [{_type, data}] = events
      assert data == "{\"test\":true}"
    end

    test "uses 'message' as default event type" do
      chunk = "data: hello\n\n"
      {[{event_type, data}], _leftover} = SSE.parse_chunk(chunk)

      assert event_type == "message"
      assert data == "hello"
    end
  end

  describe "parse_stream/1" do
    test "transforms a stream of chunks into events" do
      chunks = [
        "event: start\ndata: {\"a\":1}\n\n",
        "event: delta\ndata: {\"b\":2}\n\n"
      ]

      events = chunks |> Stream.map(& &1) |> SSE.parse_stream() |> Enum.to_list()

      assert length(events) == 2
      assert {"start", _} = Enum.at(events, 0)
      assert {"delta", _} = Enum.at(events, 1)
    end
  end
end
