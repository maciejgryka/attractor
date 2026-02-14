defmodule Attractor.Pipeline.Handler.CodergenBackend.AgentBackend do
  @moduledoc """
  Codergen backend that uses an Agent Session to execute coding tasks.

  Creates a fresh Agent Session per node execution, submits the prompt,
  waits for completion, and returns the result as an Outcome.
  """

  alias Attractor.Agent.ExecutionEnv.Local, as: LocalEnv
  alias Attractor.Agent.Profile
  alias Attractor.Agent.Session
  alias Attractor.Agent.Session.Config, as: SessionConfig
  alias Attractor.Agent.Turn.AssistantTurn
  alias Attractor.LLM.Client
  alias Attractor.Pipeline.State.{Context, Outcome}

  @doc """
  Run a coding task via an Agent Session.

  Expects the pipeline context to contain:
    - `"__working_dir__"` or `"working_dir"` — the agent's working directory
    - `"__llm_client__"` — a started LLM Client pid (optional, will create from env if missing)

  The node's `llm_provider` and `llm_model` attributes control which profile and model to use.
  """
  @spec run(term(), String.t(), Context.t()) :: Outcome.t()
  def run(node, prompt, context) do
    working_dir = resolve_working_dir(context)
    graph_goal = Context.get(context, "graph.goal", "")
    logs_root = Context.get(context, "__logs_root__", "")

    # Build the full prompt with goal context
    full_prompt = build_full_prompt(prompt, graph_goal)

    # Resolve LLM client
    case resolve_llm_client(context) do
      {:ok, client} ->
        run_session(node, full_prompt, working_dir, client, logs_root)

      {:error, reason} ->
        Outcome.fail("Failed to resolve LLM client: #{inspect(reason)}")
    end
  end

  defp run_session(node, prompt, working_dir, client, logs_root) do
    # Build profile based on node's provider/model settings
    profile = build_profile(node)

    # Build execution environment
    exec_env = LocalEnv.new(working_dir: working_dir)

    # Build complete_fn that routes through the LLM Client
    complete_fn = fn request -> Client.complete(client, request) end

    # Build session config
    config =
      SessionConfig.new(reasoning_effort: normalize_reasoning_effort(node.reasoning_effort))

    # Start a fresh session
    case Session.start_link(
           profile: profile,
           exec_env: exec_env,
           complete_fn: complete_fn,
           config: config
         ) do
      {:ok, pid} ->
        try do
          # Submit the prompt and wait for completion (blocking call)
          :ok = Session.submit(pid, prompt)

          # Get the final state and history
          state = Session.get_state(pid)
          history = Session.get_history(pid)

          # Write logs
          write_agent_logs(logs_root, node.id, prompt, history)

          # Build outcome from session result
          build_outcome(state, history)
        after
          Session.close(pid)
        end

      {:error, reason} ->
        Outcome.fail("Failed to start agent session: #{inspect(reason)}")
    end
  end

  defp build_profile(node) do
    provider = if node.llm_provider == "", do: "anthropic", else: node.llm_provider
    model = if node.llm_model != "", do: node.llm_model

    case provider do
      "anthropic" ->
        opts = if model, do: [model: model], else: []
        Profile.Anthropic.new(opts)

      "openai" ->
        opts = if model, do: [model: model], else: []
        Profile.OpenAI.new(opts)

      "gemini" ->
        opts = if model, do: [model: model], else: []
        Profile.Gemini.new(opts)

      _ ->
        Profile.Anthropic.new()
    end
  end

  defp build_full_prompt(prompt, "") do
    prompt
  end

  defp build_full_prompt(prompt, goal) do
    """
    ## Pipeline Goal
    #{goal}

    ## Task
    #{prompt}
    """
  end

  defp resolve_working_dir(context) do
    Context.get(context, "__working_dir__") ||
      Context.get(context, "working_dir") ||
      File.cwd!()
  end

  defp resolve_llm_client(context) do
    case Context.get(context, "__llm_client__") do
      nil -> Client.from_env()
      client -> {:ok, client}
    end
  end

  defp normalize_reasoning_effort(""), do: nil
  defp normalize_reasoning_effort(effort), do: effort

  defp build_outcome(state, history) do
    # Extract the last assistant response from history
    last_response = extract_last_response(history)
    tool_calls = extract_all_tool_calls(history)

    case state.state do
      s when s in [:idle, :closed] ->
        Outcome.success(
          notes: "Agent session completed",
          context_updates: %{
            "last_response" => String.slice(last_response || "", 0, 500),
            "tool_call_count" => length(tool_calls)
          }
        )

      _ ->
        Outcome.fail("Agent session ended in unexpected state: #{state.state}")
    end
  end

  defp extract_last_response(history) do
    history
    |> Enum.reverse()
    |> Enum.find_value(fn
      %AssistantTurn{content: content} when is_binary(content) and content != "" -> content
      _ -> nil
    end)
  end

  defp extract_all_tool_calls(history) do
    Enum.flat_map(history, fn
      %AssistantTurn{tool_calls: calls} when is_list(calls) -> calls
      _ -> []
    end)
  end

  defp write_agent_logs("", _node_id, _prompt, _history), do: :ok
  defp write_agent_logs(nil, _node_id, _prompt, _history), do: :ok

  defp write_agent_logs(logs_root, node_id, prompt, history) do
    stage_dir = Path.join(logs_root, node_id)
    File.mkdir_p(stage_dir)

    # Write prompt
    File.write(Path.join(stage_dir, "prompt.md"), prompt)

    # Write last response
    last_response = extract_last_response(history) || ""
    File.write(Path.join(stage_dir, "response.md"), last_response)

    # Write tool calls as JSON
    tool_calls = extract_all_tool_calls(history)

    tool_calls_data =
      Enum.map(tool_calls, fn tc ->
        %{
          "name" => Map.get(tc, :name, Map.get(tc, "name", "")),
          "arguments" => Map.get(tc, :arguments, Map.get(tc, "arguments", %{}))
        }
      end)

    File.write(
      Path.join(stage_dir, "tool_calls.json"),
      Jason.encode!(tool_calls_data, pretty: true)
    )
  end
end
