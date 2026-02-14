defmodule Attractor.Agent.Tool.Shared.ReadFile do
  @moduledoc "read_file tool implementation."

  alias Attractor.Agent.Tool.{Definition, RegisteredTool}
  alias Attractor.Agent.ExecutionEnv.Local

  @spec registered_tool() :: RegisteredTool.t()
  def registered_tool do
    RegisteredTool.new(definition(), &execute/2)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "read_file",
      "Read a file from the filesystem. Returns line-numbered content.",
      %{
        "type" => "object",
        "properties" => %{
          "file_path" => %{
            "type" => "string",
            "description" => "Absolute path to the file to read."
          },
          "offset" => %{
            "type" => "integer",
            "description" => "1-based line number to start reading from."
          },
          "limit" => %{
            "type" => "integer",
            "description" => "Maximum number of lines to read. Default: 2000."
          }
        },
        "required" => ["file_path"]
      }
    )
  end

  @spec execute(map(), term()) :: {:ok, String.t()} | {:error, String.t()}
  def execute(args, env) do
    file_path = args["file_path"] || args[:file_path]
    offset = args["offset"] || args[:offset]
    limit = args["limit"] || args[:limit]

    Local.read_file(env, file_path, offset, limit)
  end
end
