defmodule Attractor.Agent.Tool.Gemini.ListDir do
  @moduledoc "Gemini-specific list_dir tool for directory listing."

  alias Attractor.Agent.Tool.{Definition, RegisteredTool}
  alias Attractor.Agent.ExecutionEnv.Local

  @spec registered_tool() :: RegisteredTool.t()
  def registered_tool do
    RegisteredTool.new(definition(), &execute/2)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "list_dir",
      "List the contents of a directory.",
      %{
        "type" => "object",
        "properties" => %{
          "path" => %{
            "type" => "string",
            "description" => "Directory path to list. Default: working directory."
          },
          "depth" => %{
            "type" => "integer",
            "description" => "Maximum depth to recurse. Default: 1."
          }
        },
        "required" => []
      }
    )
  end

  @spec execute(map(), term()) :: {:ok, String.t()} | {:error, String.t()}
  def execute(args, env) do
    path = args["path"] || args[:path] || Local.working_directory(env)
    depth = args["depth"] || args[:depth] || 1

    case Local.list_directory(env, path, depth) do
      {:ok, entries} ->
        output =
          entries
          |> Enum.map(fn entry ->
            type = if entry.is_dir, do: "dir", else: "file"
            size = if entry.size, do: " (#{entry.size} bytes)", else: ""
            "#{type} #{entry.name}#{size}"
          end)
          |> Enum.join("\n")

        {:ok, output}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
