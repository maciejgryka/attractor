defmodule Attractor.Agent.Session.Context do
  @moduledoc "Context window tracking and awareness."

  alias Attractor.Agent.EventEmitter
  alias Attractor.Agent.Session.History

  @doc "Check context usage and emit warning if over 80% threshold."
  @spec check_context_usage([Attractor.Agent.Turn.t()], non_neg_integer(), String.t()) :: :ok
  def check_context_usage(history, context_window_size, session_id) do
    approx_tokens = div(History.estimate_chars(history), 4)
    threshold = round(context_window_size * 0.8)

    if approx_tokens > threshold do
      pct = round(approx_tokens / context_window_size * 100)

      EventEmitter.emit(:warning, session_id, %{
        message: "Context usage at ~#{pct}% of context window"
      })
    end

    :ok
  end
end
