defmodule Attractor.Agent.SystemPrompt.Builder do
  @moduledoc """
  Layered system prompt construction.

  Assembly order (later layers take precedence):
  1. Provider-specific base instructions
  2. Environment context
  3. Tool descriptions
  4. Project-specific instructions
  5. User instructions override
  """

  alias Attractor.Agent.ExecutionEnv.Local
  alias Attractor.Agent.SystemPrompt.{EnvironmentContext, ProjectDocs}

  @doc "Build the complete system prompt."
  @spec build(term(), Local.t(), String.t() | nil) :: String.t()
  def build(profile, env, user_instructions \\ nil) do
    profile_mod = profile.__struct__

    # 1. Provider-specific base instructions
    base = profile_mod.build_system_prompt(profile, %{}, "")

    # 2. Environment context
    env_context = EnvironmentContext.build(env, profile_mod.model(profile))

    # 3. Tool descriptions are handled by the LLM SDK (sent as tool definitions)

    # 4. Project-specific instructions
    doc_patterns = profile_mod.project_doc_patterns(profile)
    project_docs = ProjectDocs.discover(Local.working_directory(env), doc_patterns)

    # 5. Assemble
    parts =
      [
        base,
        env_context,
        if(project_docs != "", do: project_docs),
        if(user_instructions, do: "\n\n# User Instructions\n\n#{user_instructions}")
      ]
      |> Enum.reject(&is_nil/1)

    Enum.join(parts, "\n\n")
  end
end
