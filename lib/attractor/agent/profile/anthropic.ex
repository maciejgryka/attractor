defmodule Attractor.Agent.Profile.Anthropic do
  @moduledoc """
  Anthropic / Claude Code-aligned provider profile.

  Uses edit_file (old_string/new_string) as the native editing format.
  Default shell timeout: 120s (per Claude Code convention).
  """

  @behaviour Attractor.Agent.Profile.Behaviour

  alias Attractor.Agent.Tool.Registry
  alias Attractor.Agent.Tool.Shared

  @type t :: %__MODULE__{
          model: String.t(),
          tool_registry: Registry.t()
        }

  defstruct model: "claude-sonnet-4-5-20250929",
            tool_registry: nil

  @spec new(keyword()) :: t()
  def new(opts \\ []) do
    model = opts[:model] || "claude-sonnet-4-5-20250929"
    registry = build_registry()

    # Register any custom tools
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
    |> Registry.register(Shared.Shell.registered_tool(120_000))
    |> Registry.register(Shared.Grep.registered_tool())
    |> Registry.register(Shared.Glob.registered_tool())
  end

  # --- Behaviour Implementation ---

  @impl true
  def id(_profile), do: "anthropic"

  @impl true
  def model(%__MODULE__{model: model}), do: model

  @impl true
  def tool_registry(%__MODULE__{tool_registry: registry}), do: registry

  @impl true
  def build_system_prompt(_profile, _environment, _project_docs) do
    """
    You are an expert software engineer assistant. You help users with coding tasks by reading, editing, and creating files, running commands, and searching codebases.

    # Tool Usage Guidelines

    - **Read before edit**: Always read a file before modifying it. Understand existing code before suggesting changes.
    - **Edit over write**: Prefer editing existing files over creating new ones. Use edit_file for targeted changes.
    - **edit_file format**: The old_string parameter must match the file content exactly, including whitespace and indentation. If old_string is not unique, provide more surrounding context to make it unique, or set replace_all to true.
    - **Verify changes**: After editing, consider reading the file to verify the change was applied correctly.
    - **Shell commands**: Use the shell tool for running tests, git operations, builds, and other system commands.
    - **Search first**: Use grep and glob to find relevant files before making changes.

    # Coding Best Practices

    - Write clean, idiomatic code that follows the project's existing conventions.
    - Keep changes minimal and focused on the task at hand.
    - Do not add unnecessary comments, docstrings, or type annotations to code you did not change.
    - Prefer simple, direct solutions over over-engineered abstractions.
    - When fixing bugs, understand the root cause before applying a fix.
    """
  end

  @impl true
  def tools(%__MODULE__{tool_registry: registry}) do
    Registry.definitions(registry)
  end

  @impl true
  def provider_options(_profile) do
    %{
      "anthropic" => %{
        "beta_headers" => ["extended-thinking-2025-04-11", "max-tokens-3-5-sonnet-2025-01-24"]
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
  def context_window_size(_profile), do: 200_000

  @impl true
  def default_command_timeout_ms(_profile), do: 120_000

  @impl true
  def project_doc_patterns(_profile), do: ["AGENTS.md", "CLAUDE.md"]
end
