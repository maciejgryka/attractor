defmodule Attractor.Agent.SystemPrompt.EnvironmentContext do
  @moduledoc "Generates the <environment> context block for system prompts."

  alias Attractor.Agent.ExecutionEnv.Local

  @doc "Build the environment context block."
  @spec build(Local.t(), String.t(), String.t() | nil) :: String.t()
  def build(%Local{} = env, model_name, knowledge_cutoff \\ nil) do
    git_info = gather_git_info(env)
    date = Date.utc_today() |> Date.to_iso8601()

    lines =
      [
        "<environment>",
        "Working directory: #{Local.working_directory(env)}",
        "Is git repository: #{git_info.is_git}",
        if(git_info.is_git, do: "Git branch: #{git_info.branch}"),
        "Platform: #{Local.platform(env)}",
        "OS version: #{Local.os_version(env)}",
        "Today's date: #{date}",
        "Model: #{model_name}",
        if(knowledge_cutoff, do: "Knowledge cutoff: #{knowledge_cutoff}"),
        "</environment>"
      ]
      |> Enum.reject(&is_nil/1)

    Enum.join(lines, "\n")
  end

  defp gather_git_info(%Local{} = env) do
    cwd = Local.working_directory(env)

    case System.cmd("git", ["rev-parse", "--is-inside-work-tree"],
           cd: cwd,
           stderr_to_stdout: true
         ) do
      {"true\n", 0} ->
        {branch, 0} =
          System.cmd("git", ["branch", "--show-current"], cd: cwd, stderr_to_stdout: true)

        {status_out, _} =
          System.cmd("git", ["status", "--porcelain", "--short"], cd: cwd, stderr_to_stdout: true)

        status_lines = status_out |> String.split("\n", trim: true)
        modified = Enum.count(status_lines, &String.starts_with?(&1, " M"))
        untracked = Enum.count(status_lines, &String.starts_with?(&1, "??"))

        {log, _} =
          System.cmd("git", ["log", "--oneline", "-10"], cd: cwd, stderr_to_stdout: true)

        %{
          is_git: true,
          branch: String.trim(branch),
          modified: modified,
          untracked: untracked,
          recent_commits: String.trim(log)
        }

      _ ->
        %{is_git: false, branch: nil, modified: 0, untracked: 0, recent_commits: ""}
    end
  rescue
    _ -> %{is_git: false, branch: nil, modified: 0, untracked: 0, recent_commits: ""}
  end
end
