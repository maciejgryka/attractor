defmodule Attractor.Agent.Tool.OpenAI.ApplyPatch do
  @moduledoc """
  apply_patch tool for OpenAI models. Applies patches in v4a format.

  Supports: Add File, Delete File, Update File (with optional Move to).
  """

  alias Attractor.Agent.Tool.{Definition, RegisteredTool}
  alias Attractor.Agent.ExecutionEnv.Local

  @spec registered_tool() :: RegisteredTool.t()
  def registered_tool do
    RegisteredTool.new(definition(), &execute/2)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "apply_patch",
      "Apply code changes using the v4a patch format. Supports creating, deleting, and modifying files in a single operation.",
      %{
        "type" => "object",
        "properties" => %{
          "patch" => %{
            "type" => "string",
            "description" => "The patch content in v4a format."
          }
        },
        "required" => ["patch"]
      }
    )
  end

  @spec execute(map(), term()) :: {:ok, String.t()} | {:error, String.t()}
  def execute(args, env) do
    patch = args["patch"] || args[:patch]

    case parse_patch(patch) do
      {:ok, operations} ->
        results =
          Enum.map(operations, fn op ->
            apply_operation(op, env)
          end)

        errors = Enum.filter(results, &match?({:error, _}, &1))

        if errors == [] do
          messages = Enum.map(results, fn {:ok, msg} -> msg end)
          {:ok, Enum.join(messages, "\n")}
        else
          error_msgs = Enum.map(errors, fn {:error, msg} -> msg end)
          {:error, Enum.join(error_msgs, "\n")}
        end

      {:error, reason} ->
        {:error, "Patch parse error: #{reason}"}
    end
  end

  # --- Patch Parser ---

  defp parse_patch(text) do
    text = String.trim(text)

    unless String.starts_with?(text, "*** Begin Patch") do
      {:error, "Patch must start with '*** Begin Patch'"}
    else
      lines = String.split(text, "\n")
      # Remove the Begin/End Patch markers
      lines = Enum.drop(lines, 1)

      lines =
        case List.last(lines) do
          "*** End Patch" -> Enum.drop(lines, -1)
          _ -> lines
        end

      parse_operations(lines, [])
    end
  end

  defp parse_operations([], acc), do: {:ok, Enum.reverse(acc)}

  defp parse_operations(["*** Add File: " <> path | rest], acc) do
    {added_lines, remaining} = collect_added_lines(rest, [])
    op = {:add_file, String.trim(path), added_lines}
    parse_operations(remaining, [op | acc])
  end

  defp parse_operations(["*** Delete File: " <> path | rest], acc) do
    op = {:delete_file, String.trim(path)}
    parse_operations(rest, [op | acc])
  end

  defp parse_operations(["*** Update File: " <> path | rest], acc) do
    {move_to, rest} =
      case rest do
        ["*** Move to: " <> new_path | remaining] -> {String.trim(new_path), remaining}
        _ -> {nil, rest}
      end

    {hunks, remaining} = collect_hunks(rest, [])
    op = {:update_file, String.trim(path), move_to, hunks}
    parse_operations(remaining, [op | acc])
  end

  defp parse_operations(["" | rest], acc) do
    parse_operations(rest, acc)
  end

  defp parse_operations([line | _rest], _acc) do
    {:error, "Unexpected line: #{line}"}
  end

  defp collect_added_lines([], acc), do: {Enum.reverse(acc), []}

  defp collect_added_lines(["+" <> line | rest], acc) do
    collect_added_lines(rest, [line | acc])
  end

  defp collect_added_lines(lines, acc), do: {Enum.reverse(acc), lines}

  defp collect_hunks([], acc), do: {Enum.reverse(acc), []}

  defp collect_hunks(["@@ " <> hint | rest], acc) do
    {hunk_lines, remaining} = collect_hunk_lines(rest, [])
    hunk = {String.trim(hint), hunk_lines}
    collect_hunks(remaining, [hunk | acc])
  end

  defp collect_hunks(["*** End of File" | rest], acc) do
    {Enum.reverse(acc), rest}
  end

  defp collect_hunks(lines, acc), do: {Enum.reverse(acc), lines}

  defp collect_hunk_lines([], acc), do: {Enum.reverse(acc), []}

  defp collect_hunk_lines(["@@ " <> _ | _] = lines, acc) do
    {Enum.reverse(acc), lines}
  end

  defp collect_hunk_lines(["*** " <> _ | _] = lines, acc) do
    {Enum.reverse(acc), lines}
  end

  defp collect_hunk_lines([" " <> line | rest], acc) do
    collect_hunk_lines(rest, [{:context, line} | acc])
  end

  defp collect_hunk_lines(["+" <> line | rest], acc) do
    collect_hunk_lines(rest, [{:add, line} | acc])
  end

  defp collect_hunk_lines(["-" <> line | rest], acc) do
    collect_hunk_lines(rest, [{:delete, line} | acc])
  end

  defp collect_hunk_lines(["" | rest], acc) do
    collect_hunk_lines(rest, [{:context, ""} | acc])
  end

  defp collect_hunk_lines(lines, acc) do
    {Enum.reverse(acc), lines}
  end

  # --- Operation Application ---

  defp apply_operation({:add_file, path, lines}, env) do
    content = Enum.join(lines, "\n")

    case Local.write_file(env, path, content) do
      :ok -> {:ok, "Created: #{path}"}
      {:error, reason} -> {:error, "Failed to create #{path}: #{reason}"}
    end
  end

  defp apply_operation({:delete_file, path}, env) do
    full_path =
      if Path.type(path) == :absolute,
        do: path,
        else: Path.join(Local.working_directory(env), path)

    case File.rm(full_path) do
      :ok -> {:ok, "Deleted: #{path}"}
      {:error, reason} -> {:error, "Failed to delete #{path}: #{inspect(reason)}"}
    end
  end

  defp apply_operation({:update_file, path, move_to, hunks}, env) do
    full_path =
      if Path.type(path) == :absolute,
        do: path,
        else: Path.join(Local.working_directory(env), path)

    case File.read(full_path) do
      {:ok, content} ->
        case apply_hunks(content, hunks) do
          {:ok, new_content} ->
            target_path = move_to || path

            case Local.write_file(env, target_path, new_content) do
              :ok ->
                if move_to && move_to != path do
                  File.rm(full_path)
                  {:ok, "Updated and moved: #{path} -> #{move_to}"}
                else
                  {:ok, "Updated: #{path}"}
                end

              {:error, reason} ->
                {:error, "Failed to write #{target_path}: #{reason}"}
            end

          {:error, reason} ->
            {:error, "Failed to apply hunks to #{path}: #{reason}"}
        end

      {:error, :enoent} ->
        {:error, "File not found: #{path}"}

      {:error, reason} ->
        {:error, "Failed to read #{path}: #{inspect(reason)}"}
    end
  end

  defp apply_hunks(content, hunks) do
    lines = String.split(content, "\n")

    result =
      Enum.reduce_while(hunks, {:ok, lines}, fn {_hint, hunk_lines}, {:ok, current_lines} ->
        case apply_single_hunk(current_lines, hunk_lines) do
          {:ok, new_lines} -> {:cont, {:ok, new_lines}}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end)

    case result do
      {:ok, new_lines} -> {:ok, Enum.join(new_lines, "\n")}
      error -> error
    end
  end

  defp apply_single_hunk(lines, hunk_lines) do
    # Extract context lines (before any changes) to find the location
    context_lines =
      hunk_lines
      |> Enum.take_while(fn
        {:context, _} -> true
        _ -> false
      end)
      |> Enum.map(fn {:context, l} -> l end)

    # Find the start position using context
    start_pos = find_context_position(lines, context_lines, hunk_lines)

    case start_pos do
      nil -> {:error, "Could not locate hunk context in file"}
      pos -> apply_hunk_at(lines, hunk_lines, pos)
    end
  end

  defp find_context_position(lines, _context_lines, hunk_lines) do
    # Build the expected sequence of old lines (context + deleted)
    old_lines =
      hunk_lines
      |> Enum.flat_map(fn
        {:context, l} -> [l]
        {:delete, l} -> [l]
        {:add, _} -> []
      end)

    if old_lines == [] do
      # No context or deletions - append at end
      length(lines)
    else
      # Find matching position
      window = length(old_lines)

      Enum.find(0..(length(lines) - 1), fn idx ->
        candidate = Enum.slice(lines, idx, window)
        candidate == old_lines
      end)
    end
  end

  defp apply_hunk_at(lines, hunk_lines, start_pos) do
    # Count how many original lines this hunk covers
    old_line_count =
      Enum.count(hunk_lines, fn
        {:context, _} -> true
        {:delete, _} -> true
        {:add, _} -> false
      end)

    # Build new lines for this section
    new_section =
      Enum.flat_map(hunk_lines, fn
        {:context, l} -> [l]
        {:add, l} -> [l]
        {:delete, _} -> []
      end)

    before = Enum.take(lines, start_pos)
    after_ = Enum.drop(lines, start_pos + old_line_count)

    {:ok, before ++ new_section ++ after_}
  end
end
