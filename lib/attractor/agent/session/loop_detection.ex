defmodule Attractor.Agent.Session.LoopDetection do
  @moduledoc """
  Detects repeating patterns in tool call history.

  Tracks tool call signatures (name + arguments hash) and checks for
  repeating patterns of length 1, 2, or 3 within a sliding window.
  """

  alias Attractor.Agent.Turn.AssistantTurn

  @doc "Check if the recent tool calls form a repeating pattern."
  @spec detect_loop([Attractor.Agent.Turn.t()], non_neg_integer()) :: boolean()
  def detect_loop(history, window_size) do
    signatures = extract_signatures(history, window_size)

    if length(signatures) < window_size do
      false
    else
      recent = Enum.take(signatures, -window_size)
      check_patterns(recent, window_size)
    end
  end

  defp extract_signatures(history, max) do
    history
    |> Enum.flat_map(fn
      %AssistantTurn{tool_calls: calls} when is_list(calls) and calls != [] ->
        Enum.map(calls, &signature/1)

      _ ->
        []
    end)
    |> Enum.take(-max)
  end

  defp signature(tool_call) do
    name = tool_call[:name] || tool_call["name"] || ""
    args = tool_call[:arguments] || tool_call["arguments"] || %{}
    args_hash = :erlang.phash2(args)
    {name, args_hash}
  end

  defp check_patterns(recent, window_size) do
    Enum.any?([1, 2, 3], fn pattern_len ->
      if rem(window_size, pattern_len) != 0 do
        false
      else
        pattern = Enum.take(recent, pattern_len)

        Enum.all?(
          0..(div(window_size, pattern_len) - 1),
          fn chunk_idx ->
            chunk = Enum.slice(recent, chunk_idx * pattern_len, pattern_len)
            chunk == pattern
          end
        )
      end
    end)
  end
end
