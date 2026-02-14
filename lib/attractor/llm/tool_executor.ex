defmodule Attractor.LLM.ToolExecutor do
  @moduledoc """
  Multi-step tool execution loop with parallel execution via Task.async_stream.
  """

  alias Attractor.LLM.{
    Client,
    Request,
    Response,
    Message,
    Tool,
    ToolCall,
    ToolResult,
    StepResult,
    GenerateResult,
    Usage
  }

  alias Attractor.LLM.Provider.Util.Retry
  alias Attractor.LLM.RetryPolicy

  @doc """
  Execute the tool loop: call the model, execute tools, repeat until done.
  """
  @spec run(pid(), Request.t(), [Tool.t()], keyword()) ::
          {:ok, GenerateResult.t()} | {:error, Exception.t()}
  def run(client, %Request{} = request, tools, opts \\ []) do
    max_rounds = Keyword.get(opts, :max_tool_rounds, 1)
    stop_when = Keyword.get(opts, :stop_when)
    retry_policy = Keyword.get(opts, :retry_policy, %RetryPolicy{})

    tool_map = build_tool_map(tools)
    do_loop(client, request, tool_map, max_rounds, stop_when, retry_policy, [], 0)
  end

  defp do_loop(client, request, tool_map, max_rounds, stop_when, retry_policy, steps, round_num) do
    # Make the LLM call (with retry)
    call_result =
      Retry.with_retry(
        fn -> Client.complete(client, request) end,
        retry_policy
      )

    case call_result do
      {:error, error} ->
        {:error, error}

      {:ok, %Response{} = response} ->
        tool_calls = extract_tool_calls(response)
        has_tool_calls = tool_calls != [] and response.finish_reason.reason == :tool_calls

        # Execute tools if the model wants to call them
        tool_results =
          if has_tool_calls do
            execute_all_tools(tool_map, tool_calls)
          else
            []
          end

        step = build_step_result(response, tool_calls, tool_results)
        steps = steps ++ [step]

        # Check stop conditions
        cond do
          not has_tool_calls ->
            {:ok, build_generate_result(steps)}

          round_num >= max_rounds ->
            {:ok, build_generate_result(steps)}

          stop_when != nil and stop_when.(steps) ->
            {:ok, build_generate_result(steps)}

          true ->
            # Continue conversation with tool results
            new_messages = append_tool_results(request.messages, response, tool_results)
            new_request = %{request | messages: new_messages}

            do_loop(
              client,
              new_request,
              tool_map,
              max_rounds,
              stop_when,
              retry_policy,
              steps,
              round_num + 1
            )
        end
    end
  end

  @doc """
  Execute all tool calls concurrently.
  """
  @spec execute_all_tools(map(), [ToolCall.t()]) :: [ToolResult.t()]
  def execute_all_tools(tool_map, tool_calls) do
    tool_calls
    |> Task.async_stream(
      fn tool_call ->
        execute_single_tool(tool_map, tool_call)
      end,
      timeout: 120_000,
      on_timeout: :kill_task,
      ordered: true
    )
    |> Enum.map(fn
      {:ok, result} ->
        result

      {:exit, _reason} ->
        %ToolResult{
          tool_call_id: "unknown",
          content: "Tool execution timed out",
          is_error: true
        }
    end)
  end

  defp execute_single_tool(tool_map, %ToolCall{} = tool_call) do
    case Map.get(tool_map, tool_call.name) do
      nil ->
        %ToolResult{
          tool_call_id: tool_call.id,
          content: "Unknown tool: #{tool_call.name}",
          is_error: true
        }

      %Tool{execute: nil} ->
        # Passive tool -- should not reach here in the loop
        %ToolResult{
          tool_call_id: tool_call.id,
          content: "Tool has no execute handler",
          is_error: true
        }

      %Tool{execute: execute_fn} ->
        try do
          result = execute_fn.(tool_call.arguments)
          content = normalize_result(result)

          %ToolResult{
            tool_call_id: tool_call.id,
            content: content,
            is_error: false
          }
        rescue
          e ->
            %ToolResult{
              tool_call_id: tool_call.id,
              content: "Tool execution error: #{Exception.message(e)}",
              is_error: true
            }
        end
    end
  end

  defp normalize_result(result) when is_binary(result), do: result
  defp normalize_result(result) when is_map(result), do: result
  defp normalize_result(result) when is_list(result), do: result
  defp normalize_result(result), do: inspect(result)

  defp extract_tool_calls(%Response{message: %{content: content}}) do
    content
    |> Enum.filter(&(&1.kind == :tool_call))
    |> Enum.map(fn part ->
      tc = part.tool_call

      %ToolCall{
        id: tc.id,
        name: tc.name,
        arguments: normalize_arguments(tc.arguments),
        raw_arguments: if(is_binary(tc.arguments), do: tc.arguments, else: nil)
      }
    end)
  end

  defp normalize_arguments(args) when is_map(args), do: args

  defp normalize_arguments(args) when is_binary(args) do
    case Jason.decode(args) do
      {:ok, parsed} -> parsed
      {:error, _} -> %{"raw" => args}
    end
  end

  defp normalize_arguments(_), do: %{}

  defp append_tool_results(messages, response, tool_results) do
    # Append the assistant message
    messages = messages ++ [response.message]

    # Append tool result messages
    tool_messages =
      Enum.map(tool_results, fn result ->
        Message.tool_result(result.tool_call_id, result.content, result.is_error)
      end)

    messages ++ tool_messages
  end

  defp build_step_result(response, tool_calls, tool_results) do
    %StepResult{
      text: Response.text(response),
      reasoning: Response.reasoning(response),
      tool_calls: tool_calls,
      tool_results: tool_results,
      finish_reason: response.finish_reason,
      usage: response.usage,
      response: response,
      warnings: response.warnings
    }
  end

  defp build_generate_result(steps) do
    final_step = List.last(steps)

    total_usage =
      steps
      |> Enum.map(& &1.usage)
      |> Enum.reduce(%Usage{}, &Usage.add(&2, &1))

    %GenerateResult{
      text: final_step.text,
      reasoning: final_step.reasoning,
      tool_calls: final_step.tool_calls,
      tool_results: final_step.tool_results,
      finish_reason: final_step.finish_reason,
      usage: final_step.usage,
      total_usage: total_usage,
      steps: steps,
      response: final_step.response
    }
  end

  defp build_tool_map(tools) do
    tools
    |> Enum.filter(& &1.execute)
    |> Map.new(&{&1.name, &1})
  end
end
