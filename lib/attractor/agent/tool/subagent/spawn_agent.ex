defmodule Attractor.Agent.Tool.Subagent.SpawnAgent do
  @moduledoc "spawn_agent tool for creating subagent sessions."

  alias Attractor.Agent.Session
  alias Attractor.Agent.Session.Config
  alias Attractor.Agent.Tool.{Definition, RegisteredTool}

  @spec registered_tool(non_neg_integer(), term(), term(), function()) :: RegisteredTool.t()
  def registered_tool(current_depth, profile, exec_env, complete_fn) do
    RegisteredTool.new(definition(), fn args, _env ->
      execute(args, current_depth, profile, exec_env, complete_fn)
    end)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "spawn_agent",
      "Spawn a subagent to handle a scoped task autonomously.",
      %{
        "type" => "object",
        "properties" => %{
          "task" => %{
            "type" => "string",
            "description" => "Natural language task description for the subagent."
          },
          "working_dir" => %{
            "type" => "string",
            "description" => "Subdirectory to scope the agent to."
          },
          "max_turns" => %{
            "type" => "integer",
            "description" => "Turn limit for the subagent. Default: 0 (unlimited)."
          }
        },
        "required" => ["task"]
      }
    )
  end

  @spec execute(map(), non_neg_integer(), term(), term(), function()) ::
          {:ok, String.t()} | {:error, String.t()}
  def execute(args, current_depth, profile, exec_env, complete_fn) do
    task = args["task"] || args[:task]
    max_turns = args["max_turns"] || args[:max_turns] || 0

    # default max_subagent_depth
    max_depth = 1

    if current_depth >= max_depth do
      {:error, "Cannot spawn subagent: maximum nesting depth (#{max_depth}) reached."}
    else
      # Optionally adjust working directory
      sub_env =
        case args["working_dir"] || args[:working_dir] do
          nil -> exec_env
          dir -> %{exec_env | working_dir: Path.expand(dir, exec_env.working_dir)}
        end

      config = Config.new(max_turns: max_turns)

      case Session.start_link(
             profile: profile,
             exec_env: sub_env,
             complete_fn: complete_fn,
             config: config,
             depth: current_depth + 1,
             name: nil
           ) do
        {:ok, pid} ->
          # Submit the task and wait for completion
          :ok = Session.submit(pid, task)

          # Wait for the session to finish processing
          wait_for_completion(pid, 600_000)

        {:error, reason} ->
          {:error, "Failed to spawn subagent: #{inspect(reason)}"}
      end
    end
  end

  defp wait_for_completion(pid, timeout) do
    start = System.monotonic_time(:millisecond)
    do_wait(pid, start, timeout)
  end

  defp do_wait(pid, start, timeout) do
    elapsed = System.monotonic_time(:millisecond) - start

    if elapsed > timeout do
      Session.abort(pid)
      {:error, "Subagent timed out after #{timeout}ms"}
    else
      state = Session.get_state(pid)

      if state.state in [:idle, :closed] do
        # Extract the last assistant response as the result
        history = Session.get_history(pid)

        output =
          history
          |> Enum.reverse()
          |> Enum.find_value("", fn
            %Attractor.Agent.Turn.AssistantTurn{content: c} when is_binary(c) and c != "" -> c
            _ -> nil
          end)

        turns = length(history)
        {:ok, "Subagent completed (#{turns} turns).\n\nResult:\n#{output}"}
      else
        Process.sleep(500)
        do_wait(pid, start, timeout)
      end
    end
  end
end
