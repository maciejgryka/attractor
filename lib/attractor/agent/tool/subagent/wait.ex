defmodule Attractor.Agent.Tool.Subagent.Wait do
  @moduledoc "wait tool for waiting on subagent completion."

  alias Attractor.Agent.Session
  alias Attractor.Agent.Tool.{Definition, RegisteredTool}

  @spec registered_tool(%{String.t() => pid()}) :: RegisteredTool.t()
  def registered_tool(subagents_ref) do
    RegisteredTool.new(definition(), fn args, _env ->
      execute(args, subagents_ref)
    end)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "wait",
      "Wait for a subagent to complete and return its result.",
      %{
        "type" => "object",
        "properties" => %{
          "agent_id" => %{
            "type" => "string",
            "description" => "ID of the subagent to wait for."
          }
        },
        "required" => ["agent_id"]
      }
    )
  end

  defp execute(args, subagents_ref) do
    agent_id = args["agent_id"] || args[:agent_id]

    case Map.get(subagents_ref, agent_id) do
      nil ->
        {:error, "Unknown agent ID: #{agent_id}"}

      pid ->
        wait_for_idle(pid, 600_000)
    end
  end

  defp wait_for_idle(pid, timeout) do
    start = System.monotonic_time(:millisecond)
    do_wait(pid, start, timeout)
  end

  defp do_wait(pid, start, timeout) do
    elapsed = System.monotonic_time(:millisecond) - start

    if elapsed > timeout do
      {:error, "Timed out waiting for subagent"}
    else
      state = Session.get_state(pid)

      if state.state in [:idle, :closed] do
        history = Session.get_history(pid)

        output =
          history
          |> Enum.reverse()
          |> Enum.find_value("", fn
            %Attractor.Agent.Turn.AssistantTurn{content: c} when is_binary(c) and c != "" -> c
            _ -> nil
          end)

        turns = length(history)
        success = state.state != :closed

        {:ok,
         "Agent #{if success, do: "completed", else: "closed"} (#{turns} turns).\n\n#{output}"}
      else
        Process.sleep(500)
        do_wait(pid, start, timeout)
      end
    end
  end
end
