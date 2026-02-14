defmodule Attractor.Pipeline.Handler.ToolHandler do
  @moduledoc """
  External tool execution handler (parallelogram shape).
  Executes a shell command configured via node attributes.
  """
  @behaviour Attractor.Pipeline.Handler

  alias Attractor.Pipeline.State.Outcome

  @impl true
  def execute(node, context, _graph, _logs_root) do
    command = Map.get(node.attrs, "tool_command", "")

    if command == "" do
      {Outcome.fail("No tool_command specified"), context}
    else
      timeout = node.timeout || 30_000

      try do
        case System.cmd("sh", ["-c", command],
               stderr_to_stdout: true,
               timeout: timeout
             ) do
          {output, 0} ->
            {Outcome.success(
               context_updates: %{"tool.output" => output},
               notes: "Tool completed: #{command}"
             ), context}

          {output, exit_code} ->
            {Outcome.fail("Tool exited with code #{exit_code}: #{String.slice(output, 0, 200)}"),
             context}
        end
      rescue
        e ->
          {Outcome.fail("Tool execution error: #{Exception.message(e)}"), context}
      end
    end
  end
end
