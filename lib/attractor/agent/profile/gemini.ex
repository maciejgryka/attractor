defmodule Attractor.Agent.Profile.Gemini do
  @moduledoc """
  Gemini / gemini-cli-aligned provider profile.

  Includes additional tools: read_many_files and list_dir.
  Default shell timeout: 10s.
  """

  @behaviour Attractor.Agent.Profile.Behaviour

  alias Attractor.Agent.Tool.Registry
  alias Attractor.Agent.Tool.Shared
  alias Attractor.Agent.Tool.Gemini.{ReadManyFiles, ListDir}

  @type t :: %__MODULE__{
          model: String.t(),
          tool_registry: Registry.t()
        }

  defstruct model: "gemini-2.5-flash",
            tool_registry: nil

  @spec new(keyword()) :: t()
  def new(opts \\ []) do
    model = opts[:model] || "gemini-2.5-flash"
    registry = build_registry()

    registry =
      Enum.reduce(opts[:custom_tools] || [], registry, fn tool, reg ->
        Registry.register(reg, tool)
      end)

    %__MODULE__{model: model, tool_registry: registry}
  end

  defp build_registry do
    Registry.new()
    |> Registry.register(Shared.ReadFile.registered_tool())
    |> Registry.register(Shared.WriteFile.registered_tool())
    |> Registry.register(Shared.EditFile.registered_tool())
    |> Registry.register(Shared.Shell.registered_tool(10_000))
    |> Registry.register(Shared.Grep.registered_tool())
    |> Registry.register(Shared.Glob.registered_tool())
    |> Registry.register(ReadManyFiles.registered_tool())
    |> Registry.register(ListDir.registered_tool())
  end

  # --- Behaviour Implementation ---

  @impl true
  def id(_profile), do: "gemini"

  @impl true
  def model(%__MODULE__{model: model}), do: model

  @impl true
  def tool_registry(%__MODULE__{tool_registry: registry}), do: registry

  @impl true
  def build_system_prompt(_profile, _environment, _project_docs) do
    """
    You are an expert software engineer assistant. You help users with coding tasks by reading, editing, and creating files, running commands, and searching codebases.

    # Tool Usage Guidelines

    - **Read before edit**: Always read a file before modifying it. Use read_many_files for batch reading.
    - **edit_file**: Use search-and-replace editing. The old_string must match exactly.
    - **list_dir**: Use to explore directory structure before diving into files.
    - **Shell commands**: Use the shell tool for running tests, git operations, builds, and other system commands.
    - **Search first**: Use grep and glob to find relevant files before making changes.

    # GEMINI.md

    Check for GEMINI.md files in the project root and subdirectories for project-specific instructions.

    # Coding Best Practices

    - Write clean, idiomatic code that follows the project's existing conventions.
    - Keep changes minimal and focused on the task at hand.
    - Prefer simple, direct solutions over over-engineered abstractions.
    """
  end

  @impl true
  def tools(%__MODULE__{tool_registry: registry}) do
    Registry.definitions(registry)
  end

  @impl true
  def provider_options(_profile) do
    %{
      "gemini" => %{
        "safety_settings" => []
      }
    }
  end

  @impl true
  def supports_reasoning?(_profile), do: true

  @impl true
  def supports_streaming?(_profile), do: true

  @impl true
  def supports_parallel_tool_calls?(_profile), do: true

  @impl true
  def context_window_size(_profile), do: 1_000_000

  @impl true
  def default_command_timeout_ms(_profile), do: 10_000

  @impl true
  def project_doc_patterns(_profile), do: ["AGENTS.md", "GEMINI.md"]
end
