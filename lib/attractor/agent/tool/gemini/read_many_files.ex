defmodule Attractor.Agent.Tool.Gemini.ReadManyFiles do
  @moduledoc "Gemini-specific read_many_files tool for batch file reading."

  alias Attractor.Agent.ExecutionEnv.Local
  alias Attractor.Agent.Tool.{Definition, RegisteredTool}

  @spec registered_tool() :: RegisteredTool.t()
  def registered_tool do
    RegisteredTool.new(definition(), &execute/2)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "read_many_files",
      "Read multiple files at once. Returns line-numbered content for each file.",
      %{
        "type" => "object",
        "properties" => %{
          "file_paths" => %{
            "type" => "array",
            "items" => %{"type" => "string"},
            "description" => "List of absolute file paths to read."
          }
        },
        "required" => ["file_paths"]
      }
    )
  end

  @spec execute(map(), term()) :: {:ok, String.t()} | {:error, String.t()}
  def execute(args, env) do
    paths = args["file_paths"] || args[:file_paths] || []

    results =
      Enum.map(paths, fn path ->
        case Local.read_file(env, path, nil, nil) do
          {:ok, content} -> "=== #{path} ===\n#{content}"
          {:error, reason} -> "=== #{path} ===\nError: #{reason}"
        end
      end)

    {:ok, Enum.join(results, "\n\n")}
  end
end
