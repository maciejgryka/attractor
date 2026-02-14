defmodule Attractor.Agent.Tool.Shared.Glob do
  @moduledoc "glob tool implementation. Finds files by pattern, sorted by modification time."

  alias Attractor.Agent.ExecutionEnv.Local
  alias Attractor.Agent.Tool.{Definition, RegisteredTool}

  @spec registered_tool() :: RegisteredTool.t()
  def registered_tool do
    RegisteredTool.new(definition(), &execute/2)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "glob",
      "Find files matching a glob pattern, sorted by modification time (newest first).",
      %{
        "type" => "object",
        "properties" => %{
          "pattern" => %{
            "type" => "string",
            "description" => "Glob pattern (e.g., \"**/*.ts\")."
          },
          "path" => %{
            "type" => "string",
            "description" => "Base directory. Default: working directory."
          }
        },
        "required" => ["pattern"]
      }
    )
  end

  @spec execute(map(), term()) :: {:ok, String.t()} | {:error, String.t()}
  def execute(args, env) do
    pattern = args["pattern"] || args[:pattern]
    path = args["path"] || args[:path] || Local.working_directory(env)

    {:ok, matches} = Local.glob(env, pattern, path)

    case matches do
      [] ->
        {:ok, "No files found matching pattern: #{pattern}"}

      _ ->
        output = Enum.join(matches, "\n")
        {:ok, output}
    end
  end
end
