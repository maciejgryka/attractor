defmodule Attractor.Agent.Tool.Shared.Shell do
  @moduledoc "shell tool implementation. Executes commands with timeout enforcement."

  alias Attractor.Agent.ExecutionEnv.ExecResult
  alias Attractor.Agent.ExecutionEnv.Local
  alias Attractor.Agent.Tool.{Definition, RegisteredTool}

  @spec registered_tool(non_neg_integer()) :: RegisteredTool.t()
  def registered_tool(default_timeout_ms \\ 10_000) do
    RegisteredTool.new(definition(), fn args, env ->
      execute(args, env, default_timeout_ms)
    end)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "shell",
      "Execute a shell command. Returns stdout, stderr, and exit code.",
      %{
        "type" => "object",
        "properties" => %{
          "command" => %{
            "type" => "string",
            "description" => "The shell command to execute."
          },
          "timeout_ms" => %{
            "type" => "integer",
            "description" => "Command timeout in milliseconds. Overrides the default timeout."
          },
          "description" => %{
            "type" => "string",
            "description" => "Human-readable description of what this command does."
          }
        },
        "required" => ["command"]
      }
    )
  end

  @spec execute(map(), term(), non_neg_integer()) :: {:ok, String.t()} | {:error, String.t()}
  def execute(args, env, default_timeout_ms) do
    command = args["command"] || args[:command]
    timeout_ms = args["timeout_ms"] || args[:timeout_ms] || default_timeout_ms

    # Cap at max_command_timeout_ms (600s)
    timeout_ms = min(timeout_ms, 600_000)

    result = Local.exec_command(env, command, timeout_ms, nil, nil)

    output = format_result(result, timeout_ms)
    {:ok, output}
  end

  defp format_result(%ExecResult{timed_out: true} = result, timeout_ms) do
    output = result.stdout

    output <>
      "\n\n[ERROR: Command timed out after #{timeout_ms}ms. Partial output is shown above.\n" <>
      "You can retry with a longer timeout by setting the timeout_ms parameter.]"
  end

  defp format_result(%ExecResult{} = result, _timeout_ms) do
    parts = []

    parts =
      if result.stdout == "" do
        parts
      else
        parts ++ [result.stdout]
      end

    parts =
      if result.stderr == "" do
        parts
      else
        parts ++ ["STDERR:\n#{result.stderr}"]
      end

    output = Enum.join(parts, "\n")

    if result.exit_code == 0 do
      output
    else
      output <> "\n\n[Exit code: #{result.exit_code}]"
    end
  end
end
