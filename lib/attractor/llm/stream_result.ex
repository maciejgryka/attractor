defmodule Attractor.LLM.StreamResult do
  @moduledoc """
  Wraps a stream of StreamEvent with convenience accessors.
  Provides `text_stream/1` for yielding only text deltas and
  `response/1` for the accumulated response after the stream ends.
  """

  alias Attractor.LLM.{Response, StreamAccumulator}

  @type t :: %__MODULE__{
          events: Enumerable.t(),
          accumulator: StreamAccumulator.t()
        }

  defstruct [:events, accumulator: %StreamAccumulator{}]

  @doc "Create a StreamResult from an event stream."
  @spec new(Enumerable.t()) :: t()
  def new(event_stream) do
    %__MODULE__{events: event_stream}
  end

  @doc "Return a stream of only text deltas (strings)."
  @spec text_stream(Enumerable.t()) :: Enumerable.t()
  def text_stream(event_stream) do
    event_stream
    |> Stream.filter(&(&1.type == :text_delta))
    |> Stream.map(& &1.delta)
  end

  @doc """
  Consume the entire event stream and return the accumulated Response.
  """
  @spec collect_response(Enumerable.t()) :: Response.t()
  def collect_response(event_stream) do
    acc =
      Enum.reduce(event_stream, %StreamAccumulator{}, fn event, acc ->
        StreamAccumulator.process(acc, event)
      end)

    StreamAccumulator.response(acc)
  end
end
