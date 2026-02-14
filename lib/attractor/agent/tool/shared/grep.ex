defmodule Attractor.Agent.Tool.Shared.Grep do
  @moduledoc "grep tool implementation."

  alias Attractor.Agent.Tool.{Definition, RegisteredTool}
  alias Attractor.Agent.ExecutionEnv.Local

  @spec registered_tool() :: RegisteredTool.t()
  def registered_tool do
    RegisteredTool.new(definition(), &execute/2)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "grep",
      "Search file contents using regex patterns. Returns matching lines with file paths and line numbers.",
      %{
        "type" => "object",
        "properties" => %{
          "pattern" => %{
            "type" => "string",
            "description" => "Regex pattern to search for."
          },
          "path" => %{
            "type" => "string",
            "description" => "Directory or file to search. Default: working directory."
          },
          "glob_filter" => %{
            "type" => "string",
            "description" => "File pattern filter (e.g., \"*.py\")."
          },
          "case_insensitive" => %{
            "type" => "boolean",
            "description" => "Case insensitive search. Default: false."
          },
          "max_results" => %{
            "type" => "integer",
            "description" => "Maximum number of results. Default: 100."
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

    options = [
      case_insensitive: args["case_insensitive"] || args[:case_insensitive] || false,
      glob_filter: args["glob_filter"] || args[:glob_filter],
      max_results: args["max_results"] || args[:max_results] || 100
    ]

    case Local.grep(env, pattern, path, options) do
      {:ok, ""} -> {:ok, "No matches found."}
      {:ok, output} -> {:ok, String.trim(output)}
      {:error, reason} -> {:error, reason}
    end
  end
end
