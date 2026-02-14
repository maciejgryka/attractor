defmodule Attractor.Pipeline.Handler.FanInHandler do
  @moduledoc """
  Fan-in handler (tripleoctagon shape). Consolidates results from a preceding
  parallel node and selects the best candidate.
  """
  @behaviour Attractor.Pipeline.Handler

  alias Attractor.Pipeline.State.{Context, Outcome}

  @impl true
  def execute(_node, context, _graph, _logs_root) do
    results_json = Context.get(context, "parallel.results")

    if is_nil(results_json) || results_json == "" do
      {Outcome.fail("No parallel results to evaluate"), context}
    else
      case Jason.decode(results_json) do
        {:ok, results} when is_list(results) ->
          best = heuristic_select(results)

          context_updates = %{
            "parallel.fan_in.best_id" => Map.get(best, "id", ""),
            "parallel.fan_in.best_outcome" => Map.get(best, "status", "")
          }

          if Map.get(best, "status") == "fail" and
               length(results) == Enum.count(results, &(Map.get(&1, "status") == "fail")) do
            {Outcome.fail("All candidates failed", context_updates: context_updates), context}
          else
            {Outcome.success(
               context_updates: context_updates,
               notes: "Selected best candidate"
             ), context}
          end

        _ ->
          {Outcome.fail("Invalid parallel results format"), context}
      end
    end
  end

  defp heuristic_select(candidates) do
    rank = %{"success" => 0, "partial_success" => 1, "retry" => 2, "fail" => 3}

    candidates
    |> Enum.sort_by(fn c ->
      status = Map.get(c, "status", "fail")
      {Map.get(rank, status, 3), Map.get(c, "id", "")}
    end)
    |> List.first(%{"status" => "fail"})
  end
end
