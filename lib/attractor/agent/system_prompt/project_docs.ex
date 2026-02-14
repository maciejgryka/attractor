defmodule Attractor.Agent.SystemPrompt.ProjectDocs do
  @moduledoc """
  Discovery and loading of project instruction files (AGENTS.md, CLAUDE.md, GEMINI.md, etc.).

  Files are loaded from git root to working directory, with a 32KB total budget.
  """

  @budget_bytes 32 * 1024

  @doc """
  Discover and load project documentation files.

  `patterns` is a list of filename patterns to search for, e.g. ["AGENTS.md", "CLAUDE.md"].
  AGENTS.md is always included regardless of the patterns list.
  """
  @spec discover(String.t(), [String.t()]) :: String.t()
  def discover(working_dir, patterns) do
    patterns = Enum.uniq(["AGENTS.md" | patterns])
    root = git_root(working_dir) || working_dir

    # Walk from root to working_dir collecting matching files
    dirs = path_components(root, working_dir)

    docs =
      dirs
      |> Enum.flat_map(fn dir ->
        patterns
        |> Enum.map(fn pattern -> Path.join(dir, pattern) end)
        |> Enum.filter(&File.regular?/1)
        |> Enum.map(fn path ->
          case File.read(path) do
            {:ok, content} -> {path, content}
            _ -> nil
          end
        end)
        |> Enum.reject(&is_nil/1)
      end)

    # Concatenate within budget
    build_within_budget(docs)
  end

  defp build_within_budget(docs) do
    {result, _remaining} =
      Enum.reduce(docs, {"", @budget_bytes}, fn {path, content}, {acc, budget} ->
        header = "\n\n# Project Instructions: #{Path.basename(path)}\n# (from #{path})\n\n"
        needed = byte_size(header) + byte_size(content)

        if needed <= budget do
          {acc <> header <> content, budget - needed}
        else
          available = max(budget - byte_size(header) - 50, 0)
          truncated = String.slice(content, 0, available)

          {acc <> header <> truncated <> "\n[Project instructions truncated at 32KB]",
           0}
        end
      end)

    result
  end

  defp git_root(dir) do
    case System.cmd("git", ["rev-parse", "--show-toplevel"], cd: dir, stderr_to_stdout: true) do
      {root, 0} -> String.trim(root)
      _ -> nil
    end
  rescue
    _ -> nil
  end

  defp path_components(root, target) do
    root = Path.expand(root)
    target = Path.expand(target)

    if root == target do
      [root]
    else
      relative = Path.relative_to(target, root)

      relative
      |> Path.split()
      |> Enum.reduce([root], fn component, acc ->
        prev = List.last(acc)
        acc ++ [Path.join(prev, component)]
      end)
    end
  end
end
