defmodule Attractor.Pipeline.Handler.ManagerLoopHandler do
  @moduledoc """
  Manager loop handler (house shape). Orchestrates sprint-based iteration
  by supervising a child pipeline.
  """
  @behaviour Attractor.Pipeline.Handler

  alias Attractor.Pipeline.State.{Context, Outcome}

  @impl true
  def execute(node, context, _graph, _logs_root) do
    poll_interval = parse_duration(Map.get(node.attrs, "manager.poll_interval", "45000"))
    max_cycles = parse_int(Map.get(node.attrs, "manager.max_cycles", "1000"))
    stop_condition = Map.get(node.attrs, "manager.stop_condition", "")

    do_loop(context, poll_interval, max_cycles, stop_condition, 1)
  end

  defp do_loop(context, _poll_interval, max_cycles, _stop_condition, cycle)
       when cycle > max_cycles do
    {Outcome.fail("Max cycles exceeded"), context}
  end

  defp do_loop(context, poll_interval, max_cycles, stop_condition, cycle) do
    # Check child status
    child_status = Context.get_string(context, "context.stack.child.status")

    cond do
      child_status in ["completed", "failed"] ->
        child_outcome = Context.get_string(context, "context.stack.child.outcome")

        if child_outcome == "success" do
          {Outcome.success(notes: "Child completed"), context}
        else
          {Outcome.fail("Child failed"), context}
        end

      stop_condition != "" && check_stop_condition(stop_condition, context) ->
        {Outcome.success(notes: "Stop condition satisfied"), context}

      true ->
        Process.sleep(poll_interval)
        do_loop(context, poll_interval, max_cycles, stop_condition, cycle + 1)
    end
  end

  defp check_stop_condition(condition, context) do
    outcome = Attractor.Pipeline.State.Outcome.success()
    Attractor.Pipeline.Condition.evaluate(condition, outcome, context)
  end

  defp parse_int(val) when is_integer(val), do: val
  defp parse_int(val) when is_binary(val), do: String.to_integer(val)
  defp parse_int(_), do: 1000

  defp parse_duration(val) when is_integer(val), do: val
  defp parse_duration(val) when is_binary(val), do: String.to_integer(val)
  defp parse_duration(_), do: 45_000
end
