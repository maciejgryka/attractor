defmodule Attractor.LLM.Provider.Util.SSE do
  @moduledoc """
  Server-Sent Events (SSE) parser. Transforms a chunk stream into
  `{event_type, data}` tuples.
  """

  @doc """
  Parse an SSE text chunk into a list of `{event_type, data}` tuples.
  Handles multi-line data fields and event type lines.

  Returns `{events, leftover}` where leftover is any incomplete data
  that needs to be prepended to the next chunk.
  """
  @spec parse_chunk(String.t(), String.t()) :: {[{String.t(), String.t()}], String.t()}
  def parse_chunk(chunk, buffer \\ "") do
    text = buffer <> chunk
    # Split on double newlines (event boundaries)
    parts = String.split(text, ~r/\n\n/)

    # Last part may be incomplete
    {complete_events, leftover} =
      case parts do
        [] ->
          {[], ""}

        _ ->
          {List.delete_at(parts, -1), List.last(parts)}
      end

    events =
      complete_events
      |> Enum.map(&parse_event/1)
      |> Enum.reject(&is_nil/1)

    {events, leftover}
  end

  @doc """
  Create a stream transformer that parses SSE from a stream of binary chunks.
  Returns a stream of `{event_type, data}` tuples.
  """
  @spec parse_stream(Enumerable.t()) :: Enumerable.t()
  def parse_stream(chunk_stream) do
    chunk_stream
    |> Stream.transform("", fn chunk, buffer ->
      {events, leftover} = parse_chunk(chunk, buffer)
      {events, leftover}
    end)
  end

  defp parse_event(raw_event) do
    lines = String.split(raw_event, "\n")

    {event_type, data_lines} =
      Enum.reduce(lines, {nil, []}, fn line, {evt, data} ->
        cond do
          String.starts_with?(line, "event:") ->
            {String.trim(String.trim_leading(line, "event:")), data}

          String.starts_with?(line, "data:") ->
            {evt, [String.trim_leading(line, "data:") |> String.trim_leading() | data]}

          String.starts_with?(line, ":") ->
            # Comment line, skip
            {evt, data}

          String.starts_with?(line, "retry:") ->
            # Reconnection interval, skip for now
            {evt, data}

          true ->
            {evt, data}
        end
      end)

    case data_lines do
      [] ->
        nil

      _ ->
        data = data_lines |> Enum.reverse() |> Enum.join("\n")
        {event_type || "message", data}
    end
  end
end
