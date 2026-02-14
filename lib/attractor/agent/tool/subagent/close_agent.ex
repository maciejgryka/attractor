defmodule Attractor.Agent.Tool.Subagent.CloseAgent do
  @moduledoc "close_agent tool for terminating subagents."

  alias Attractor.Agent.Tool.{Definition, RegisteredTool}
  alias Attractor.Agent.Session

  @spec registered_tool(%{String.t() => pid()}) :: RegisteredTool.t()
  def registered_tool(subagents_ref) do
    RegisteredTool.new(definition(), fn args, _env ->
      execute(args, subagents_ref)
    end)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "close_agent",
      "Terminate a subagent.",
      %{
        "type" => "object",
        "properties" => %{
          "agent_id" => %{
            "type" => "string",
            "description" => "ID of the subagent to close."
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
        Session.close(pid)
        {:ok, "Agent #{agent_id} closed."}
    end
  end
end
