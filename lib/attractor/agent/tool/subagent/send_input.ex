defmodule Attractor.Agent.Tool.Subagent.SendInput do
  @moduledoc "send_input tool for communicating with running subagents."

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
      "send_input",
      "Send a message to a running subagent.",
      %{
        "type" => "object",
        "properties" => %{
          "agent_id" => %{
            "type" => "string",
            "description" => "ID of the subagent."
          },
          "message" => %{
            "type" => "string",
            "description" => "Message to send to the subagent."
          }
        },
        "required" => ["agent_id", "message"]
      }
    )
  end

  defp execute(args, subagents_ref) do
    agent_id = args["agent_id"] || args[:agent_id]
    message = args["message"] || args[:message]

    case Map.get(subagents_ref, agent_id) do
      nil ->
        {:error, "Unknown agent ID: #{agent_id}"}

      pid ->
        case Session.submit(pid, message) do
          :ok -> {:ok, "Message sent to agent #{agent_id}"}
          {:error, reason} -> {:error, "Failed to send message: #{inspect(reason)}"}
        end
    end
  end
end
