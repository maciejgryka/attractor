defmodule Attractor.Agent.Session.Loop do
  @moduledoc """
  Core agentic loop logic, designed to run as chained handle_continue callbacks.

  Each iteration: check limits -> build request -> call LLM -> process response ->
  execute tools -> drain steering -> loop detection -> continue or break.
  """

  alias Attractor.Agent.EventEmitter
  alias Attractor.Agent.Session.{Context, History, LoopDetection, State, Steering}
  alias Attractor.Agent.SystemPrompt.Builder
  alias Attractor.Agent.Tool.Executor
  alias Attractor.Agent.Turn.{AssistantTurn, ToolResultsTurn}
  alias Attractor.LLM

  @doc """
  Run a single loop iteration. Returns updated state and continuation action.

  `complete_fn` is a function of type (LLM.Request.t() -> {:ok, LLM.Response.t()} | {:error, term()}).
  """
  @spec iterate(State.t(), term(), term(), function()) ::
          {:continue, State.t()} | {:done, State.t()} | {:error, State.t(), term()}
  def iterate(%State{} = state, profile, exec_env, complete_fn) do
    config = state.config

    # 1. Check abort
    if state.abort_signaled do
      {:done, %{state | state: :closed}}
    else
      # 2. Check round limit
      cond do
        config.max_tool_rounds_per_input > 0 and
            state.round_count >= config.max_tool_rounds_per_input ->
          EventEmitter.emit(:turn_limit, state.id, %{round: state.round_count})
          {:done, %{state | state: :idle}}

        config.max_turns > 0 and History.count_turns(state.history) >= config.max_turns ->
          EventEmitter.emit(:turn_limit, state.id, %{
            total_turns: History.count_turns(state.history)
          })

          {:done, %{state | state: :idle}}

        true ->
          do_llm_call(state, profile, exec_env, complete_fn)
      end
    end
  end

  defp do_llm_call(%State{} = state, profile, exec_env, complete_fn) do
    profile_mod = profile.__struct__

    # Build system prompt
    system_prompt = Builder.build(profile, exec_env, state.config.user_instructions)

    # Convert history to messages
    messages = History.turns_to_messages(state.history)

    # Build LLM request
    tool_defs = profile_mod.tools(profile)

    request = %LLM.Request{
      model: profile_mod.model(profile),
      messages: [LLM.Message.system(system_prompt) | messages],
      tools:
        Enum.map(tool_defs, fn td ->
          %LLM.Tool{
            name: td.name,
            description: td.description,
            parameters: td.parameters
          }
        end),
      tool_choice: :auto,
      reasoning_effort: state.config.reasoning_effort,
      provider: profile_mod.id(profile),
      provider_options: profile_mod.provider_options(profile)
    }

    # Call LLM via the provided function
    case complete_fn.(request) do
      {:ok, response} ->
        process_response(state, response, profile, exec_env)

      {:error, reason} ->
        EventEmitter.emit(:error, state.id, %{message: inspect(reason)})
        {:error, %{state | state: :closed}, reason}
    end
  rescue
    e ->
      EventEmitter.emit(:error, state.id, %{message: Exception.message(e)})
      {:error, %{state | state: :closed}, Exception.message(e)}
  end

  defp process_response(%State{} = state, response, profile, exec_env) do
    profile_mod = profile.__struct__

    # Use LLM.Response helper functions when available, fall back to raw extraction
    text = extract_text(response)
    tool_calls = extract_tool_calls(response)
    reasoning = extract_reasoning(response)
    usage = extract_usage(response)
    response_id = extract_response_id(response)

    # Record assistant turn
    assistant_turn =
      AssistantTurn.new(
        content: text,
        tool_calls: tool_calls,
        reasoning: reasoning,
        usage: usage,
        response_id: response_id
      )

    state = %{state | history: state.history ++ [assistant_turn]}
    EventEmitter.emit(:assistant_text_end, state.id, %{text: text, reasoning: reasoning})

    # Check context usage
    Context.check_context_usage(
      state.history,
      profile_mod.context_window_size(profile),
      state.id
    )

    # If no tool calls, natural completion
    if tool_calls == [] do
      {:done, %{state | state: :idle}}
    else
      # Execute tool calls
      registry = profile_mod.tool_registry(profile)

      config_map = %{
        tool_output_limits: state.config.tool_output_limits,
        tool_line_limits: state.config.tool_line_limits
      }

      parallel? = profile_mod.supports_parallel_tool_calls?(profile)

      results =
        Executor.execute_all(tool_calls, registry, exec_env, state.id, config_map, parallel?)

      # Record tool results turn
      tool_results_turn = ToolResultsTurn.new(results)

      state = %{
        state
        | history: state.history ++ [tool_results_turn],
          round_count: state.round_count + 1
      }

      # Drain steering messages
      {new_queue, steering_turns} = Steering.drain_steering(state.steering_queue, state.id)
      state = %{state | steering_queue: new_queue, history: state.history ++ steering_turns}

      # Loop detection
      state =
        if state.config.enable_loop_detection do
          if LoopDetection.detect_loop(state.history, state.config.loop_detection_window) do
            warning =
              "Loop detected: the last #{state.config.loop_detection_window} " <>
                "tool calls follow a repeating pattern. Try a different approach."

            EventEmitter.emit(:loop_detection, state.id, %{message: warning})
            steering_turn = Attractor.Agent.Turn.SteeringTurn.new(warning)
            %{state | history: state.history ++ [steering_turn]}
          else
            state
          end
        else
          state
        end

      {:continue, state}
    end
  end

  # Response field extractors — handle LLM.Response structs and generic maps
  defp extract_text(%LLM.Response{} = resp), do: LLM.Response.text(resp)

  defp extract_text(%{content: content}) when is_list(content) do
    content
    |> Enum.filter(fn
      %{kind: :text} -> true
      _ -> false
    end)
    |> Enum.map_join("", fn %{text: t} -> t || "" end)
  end

  defp extract_text(%{text: text}) when is_binary(text), do: text
  defp extract_text(_), do: ""

  defp extract_tool_calls(%LLM.Response{} = resp), do: LLM.Response.tool_calls(resp)

  defp extract_tool_calls(%{content: content}) when is_list(content) do
    content
    |> Enum.filter(&(&1.kind == :tool_call))
    |> Enum.map(& &1.tool_call)
  end

  defp extract_tool_calls(_), do: []

  defp extract_reasoning(%LLM.Response{} = resp), do: LLM.Response.reasoning(resp)

  defp extract_reasoning(%{content: content}) when is_list(content) do
    content
    |> Enum.find_value(fn
      %{kind: :thinking, thinking: %{text: t}} -> t
      _ -> nil
    end)
  end

  defp extract_reasoning(_), do: nil

  defp extract_usage(%{usage: u}), do: u
  defp extract_usage(_), do: nil

  defp extract_response_id(%{id: id}), do: id
  defp extract_response_id(_), do: nil
end
