defmodule Attractor.Agent.Profile.OpenAI do
  @moduledoc """
  OpenAI / codex-rs-aligned provider profile.

  Uses apply_patch (v4a format) as the native editing format.
  Default shell timeout: 10s (per codex-rs convention).
  """

  @behaviour Attractor.Agent.Profile.Behaviour

  alias Attractor.Agent.Tool.OpenAI.ApplyPatch
  alias Attractor.Agent.Tool.Registry
  alias Attractor.Agent.Tool.Shared

  @type t :: %__MODULE__{
          model: String.t(),
          tool_registry: Registry.t()
        }

  defstruct model: "gpt-4.1",
            tool_registry: nil

  @spec new(keyword()) :: t()
  def new(opts \\ []) do
    model = opts[:model] || "gpt-4.1"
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
    |> Registry.register(ApplyPatch.registered_tool())
    |> Registry.register(Shared.Shell.registered_tool(10_000))
    |> Registry.register(Shared.Grep.registered_tool())
    |> Registry.register(Shared.Glob.registered_tool())
  end

  # --- Behaviour Implementation ---

  @impl true
  def id(_profile), do: "openai"

  @impl true
  def model(%__MODULE__{model: model}), do: model

  @impl true
  def tool_registry(%__MODULE__{tool_registry: registry}), do: registry

  @impl true
  def build_system_prompt(_profile, _environment, _project_docs) do
    """
    You are an expert software engineer assistant. You help users with coding tasks by reading, editing, and creating files, running commands, and searching codebases.

    # Tool Usage Guidelines

    - **apply_patch**: Use the apply_patch tool for all file modifications. It uses the v4a patch format supporting file creation, deletion, and updates in a single operation.
    - **Patch format**: Patches begin with `*** Begin Patch` and end with `*** End Patch`. Use `*** Add File: <path>` for new files, `*** Delete File: <path>` for deletions, and `*** Update File: <path>` with `@@` hunks for modifications.
    - **Context lines**: Include 3 lines of context (space-prefixed) above and below each change in update hunks.
    - **Read before edit**: Always read a file before modifying it.
    - **Shell commands**: Use the shell tool for running tests, git operations, builds, and other system commands. Default timeout is 10 seconds.
    - **Search first**: Use grep and glob to find relevant files before making changes.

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
    nil
  end

  @impl true
  def supports_reasoning?(_profile), do: true

  @impl true
  def supports_streaming?(_profile), do: true

  @impl true
  def supports_parallel_tool_calls?(_profile), do: true

  @impl true
  def context_window_size(_profile), do: 128_000

  @impl true
  def default_command_timeout_ms(_profile), do: 10_000

  @impl true
  def project_doc_patterns(_profile), do: ["AGENTS.md", ".codex/instructions.md"]
end
