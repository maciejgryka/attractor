defmodule Attractor.Agent.Tool.Executor do
  @moduledoc """
  Tool execution pipeline: LOOKUP -> VALIDATE -> EXECUTE -> TRUNCATE -> EMIT -> RETURN.

  Supports parallel execution via Task.async_stream when the profile allows it.
  """

  alias Attractor.Agent.Tool.{Registry, Truncation}
  alias Attractor.Agent.EventEmitter

  @type tool_result :: %{
          tool_call_id: String.t(),
          content: String.t(),
          is_error: boolean()
        }

  @doc "Execute a list of tool calls, optionally in parallel."
  @spec execute_all([map()], Registry.t(), term(), String.t(), map(), boolean()) :: [
          tool_result()
        ]
  def execute_all(tool_calls, registry, exec_env, session_id, config, parallel?) do
    if parallel? and length(tool_calls) > 1 do
      tool_calls
      |> Task.async_stream(
        fn tc -> execute_one(tc, registry, exec_env, session_id, config) end,
        max_concurrency: length(tool_calls),
        timeout: :infinity,
        ordered: true
      )
      |> Enum.map(fn {:ok, result} -> result end)
    else
      Enum.map(tool_calls, fn tc ->
        execute_one(tc, registry, exec_env, session_id, config)
      end)
    end
  end

  @doc "Execute a single tool call through the full pipeline."
  @spec execute_one(map(), Registry.t(), term(), String.t(), map()) :: tool_result()
  def execute_one(tool_call, registry, exec_env, session_id, config) do
    name = tool_call_name(tool_call)
    call_id = tool_call_id(tool_call)
    args = tool_call_args(tool_call)

    EventEmitter.emit(:tool_call_start, session_id, %{tool_name: name, call_id: call_id})

    # 1. LOOKUP
    case Registry.get(registry, name) do
      nil ->
        error_msg = "Unknown tool: #{name}"
        EventEmitter.emit(:tool_call_end, session_id, %{call_id: call_id, error: error_msg})
        %{tool_call_id: call_id, content: error_msg, is_error: true}

      registered ->
        # 2. VALIDATE (basic - ensure args is a map)
        args = if is_map(args), do: args, else: %{}

        # 3. EXECUTE
        try do
          case registered.executor.(args, exec_env) do
            {:ok, raw_output} ->
              # 4. TRUNCATE
              char_limits = Map.get(config, :tool_output_limits, %{})
              line_limits = Map.get(config, :tool_line_limits, %{})
              truncated = Truncation.truncate(raw_output, name, char_limits, line_limits)

              # 5. EMIT (full untruncated output)
              EventEmitter.emit(:tool_call_end, session_id, %{
                call_id: call_id,
                output: raw_output
              })

              # 6. RETURN (truncated output to LLM)
              %{tool_call_id: call_id, content: truncated, is_error: false}

            {:error, error_msg} ->
              EventEmitter.emit(:tool_call_end, session_id, %{
                call_id: call_id,
                error: error_msg
              })

              %{tool_call_id: call_id, content: error_msg, is_error: true}
          end
        rescue
          e ->
            error_msg = "Tool error (#{name}): #{Exception.message(e)}"

            EventEmitter.emit(:tool_call_end, session_id, %{
              call_id: call_id,
              error: error_msg
            })

            %{tool_call_id: call_id, content: error_msg, is_error: true}
        end
    end
  end

  # Extract tool call fields from various possible shapes
  defp tool_call_name(%{name: name}), do: name
  defp tool_call_name(%{"name" => name}), do: name

  defp tool_call_id(%{id: id}), do: id
  defp tool_call_id(%{"id" => id}), do: id

  defp tool_call_args(%{arguments: args}) when is_map(args), do: args

  defp tool_call_args(%{arguments: args}) when is_binary(args) do
    case Jason.decode(args) do
      {:ok, decoded} -> decoded
      _ -> %{}
    end
  end

  defp tool_call_args(%{"arguments" => args}) when is_map(args), do: args

  defp tool_call_args(%{"arguments" => args}) when is_binary(args) do
    case Jason.decode(args) do
      {:ok, decoded} -> decoded
      _ -> %{}
    end
  end

  defp tool_call_args(_), do: %{}
end
