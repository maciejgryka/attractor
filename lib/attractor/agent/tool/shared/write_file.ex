defmodule Attractor.Agent.Tool.Shared.WriteFile do
  @moduledoc "write_file tool implementation."

  alias Attractor.Agent.ExecutionEnv.Local
  alias Attractor.Agent.Tool.{Definition, RegisteredTool}

  @spec registered_tool() :: RegisteredTool.t()
  def registered_tool do
    RegisteredTool.new(definition(), &execute/2)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "write_file",
      "Write content to a file. Creates the file and parent directories if needed.",
      %{
        "type" => "object",
        "properties" => %{
          "file_path" => %{
            "type" => "string",
            "description" => "Absolute path to the file."
          },
          "content" => %{
            "type" => "string",
            "description" => "The full file content to write."
          }
        },
        "required" => ["file_path", "content"]
      }
    )
  end

  @spec execute(map(), term()) :: {:ok, String.t()} | {:error, String.t()}
  def execute(args, env) do
    file_path = args["file_path"] || args[:file_path]
    content = args["content"] || args[:content] || ""

    case Local.write_file(env, file_path, content) do
      :ok ->
        bytes = byte_size(content)
        {:ok, "Successfully wrote #{bytes} bytes to #{file_path}"}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
