defmodule Attractor.Agent.Tool.Shared.EditFile do
  @moduledoc """
  edit_file tool implementation (old_string/new_string search-and-replace).
  Native format for Anthropic and Gemini models.
  """

  alias Attractor.Agent.ExecutionEnv.Local
  alias Attractor.Agent.Tool.{Definition, RegisteredTool}

  @spec registered_tool() :: RegisteredTool.t()
  def registered_tool do
    RegisteredTool.new(definition(), &execute/2)
  end

  @spec definition() :: Definition.t()
  def definition do
    Definition.new(
      "edit_file",
      "Replace an exact string occurrence in a file. The old_string must be unique unless replace_all is true.",
      %{
        "type" => "object",
        "properties" => %{
          "file_path" => %{
            "type" => "string",
            "description" => "Absolute path to the file."
          },
          "old_string" => %{
            "type" => "string",
            "description" => "Exact text to find in the file."
          },
          "new_string" => %{
            "type" => "string",
            "description" => "Text to replace old_string with."
          },
          "replace_all" => %{
            "type" => "boolean",
            "description" => "Replace all occurrences. Default: false."
          }
        },
        "required" => ["file_path", "old_string", "new_string"]
      }
    )
  end

  @spec execute(map(), term()) :: {:ok, String.t()} | {:error, String.t()}
  def execute(args, env) do
    file_path = args["file_path"] || args[:file_path]
    old_string = args["old_string"] || args[:old_string]
    new_string = args["new_string"] || args[:new_string] || ""
    replace_all = args["replace_all"] || args[:replace_all] || false

    with {:ok, content} <- read_raw(env, file_path) do
      occurrences = count_occurrences(content, old_string)

      cond do
        occurrences == 0 ->
          # Attempt whitespace-normalized match
          case fuzzy_replace(content, old_string, new_string, replace_all) do
            {:ok, new_content, count} ->
              write_and_confirm(env, file_path, new_content, count, true)

            :no_match ->
              {:error,
               "old_string not found in #{file_path}. " <>
                 "Make sure the text matches exactly, including whitespace and indentation."}
          end

        occurrences > 1 and not replace_all ->
          {:error,
           "old_string matches #{occurrences} locations in #{file_path}. " <>
             "Provide more surrounding context to make the match unique, " <>
             "or set replace_all to true."}

        true ->
          new_content =
            if replace_all do
              String.replace(content, old_string, new_string)
            else
              replace_first(content, old_string, new_string)
            end

          write_and_confirm(
            env,
            file_path,
            new_content,
            min(occurrences, if(replace_all, do: occurrences, else: 1)),
            false
          )
      end
    end
  end

  defp read_raw(env, path) do
    full_path =
      if Path.type(path) == :absolute,
        do: path,
        else: Path.join(Local.working_directory(env), path)

    case File.read(full_path) do
      {:ok, content} -> {:ok, content}
      {:error, :enoent} -> {:error, "File not found: #{full_path}"}
      {:error, :eacces} -> {:error, "Permission denied: #{full_path}"}
      {:error, reason} -> {:error, "Error reading file: #{inspect(reason)}"}
    end
  end

  defp count_occurrences(content, search) do
    parts = String.split(content, search)
    length(parts) - 1
  end

  defp replace_first(content, old, new) do
    case String.split(content, old, parts: 2) do
      [before, after_] -> before <> new <> after_
      [_no_match] -> content
    end
  end

  defp fuzzy_replace(content, old_string, new_string, _replace_all) do
    # Normalize whitespace for matching
    normalized_content = normalize_whitespace(content)
    normalized_old = normalize_whitespace(old_string)

    if String.contains?(normalized_content, normalized_old) do
      # Find the actual text that matches after normalization
      # For simplicity, do line-by-line matching
      content_lines = String.split(content, "\n")
      old_lines = String.split(old_string, "\n")

      case find_fuzzy_match(content_lines, old_lines) do
        {:ok, start_idx, end_idx} ->
          before = Enum.take(content_lines, start_idx)
          after_ = Enum.drop(content_lines, end_idx)
          new_lines = String.split(new_string, "\n")
          new_content = Enum.join(before ++ new_lines ++ after_, "\n")
          {:ok, new_content, 1}

        :no_match ->
          :no_match
      end
    else
      :no_match
    end
  end

  defp find_fuzzy_match(content_lines, old_lines) do
    old_normalized = Enum.map(old_lines, &String.trim/1)
    window = length(old_lines)

    result =
      content_lines
      |> Enum.with_index()
      |> Enum.find(fn {_line, idx} ->
        candidate =
          content_lines
          |> Enum.slice(idx, window)
          |> Enum.map(&String.trim/1)

        candidate == old_normalized
      end)

    case result do
      {_, start_idx} -> {:ok, start_idx, start_idx + window}
      nil -> :no_match
    end
  end

  defp normalize_whitespace(text) do
    text
    |> String.replace(~r/[ \t]+/, " ")
    |> String.replace(~r/ *\n */, "\n")
    |> String.trim()
  end

  defp write_and_confirm(env, file_path, new_content, count, fuzzy?) do
    case Local.write_file(env, file_path, new_content) do
      :ok ->
        fuzzy_note = if fuzzy?, do: " (fuzzy match)", else: ""
        {:ok, "Replaced #{count} occurrence(s) in #{file_path}#{fuzzy_note}"}

      {:error, reason} ->
        {:error, reason}
    end
  end
end
