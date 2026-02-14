defmodule Attractor.Agent.Tool.Truncation do
  @moduledoc """
  Tool output truncation with character-based (primary) and line-based (secondary) stages.

  Character truncation always runs first to handle pathological cases (e.g. 10MB single-line CSVs).
  Line truncation runs second for readability.
  """

  @default_char_limits %{
    "read_file" => 50_000,
    "shell" => 30_000,
    "grep" => 20_000,
    "glob" => 20_000,
    "edit_file" => 10_000,
    "apply_patch" => 10_000,
    "write_file" => 1_000,
    "spawn_agent" => 20_000
  }

  @default_truncation_modes %{
    "read_file" => :head_tail,
    "shell" => :head_tail,
    "grep" => :tail,
    "glob" => :tail,
    "edit_file" => :tail,
    "apply_patch" => :tail,
    "write_file" => :tail,
    "spawn_agent" => :head_tail
  }

  @default_line_limits %{
    "shell" => 256,
    "grep" => 200,
    "glob" => 500
  }

  @doc "Full truncation pipeline: character-based first, then line-based."
  @spec truncate(String.t(), String.t(), map(), map()) :: String.t()
  def truncate(output, tool_name, char_overrides \\ %{}, line_overrides \\ %{}) do
    max_chars =
      Map.get(char_overrides, tool_name, Map.get(@default_char_limits, tool_name, 50_000))

    mode = Map.get(@default_truncation_modes, tool_name, :head_tail)

    # Step 1: Character-based truncation
    result = truncate_chars(output, max_chars, mode)

    # Step 2: Line-based truncation
    max_lines = Map.get(line_overrides, tool_name, Map.get(@default_line_limits, tool_name))

    if max_lines do
      truncate_lines(result, max_lines)
    else
      result
    end
  end

  @doc "Character-based truncation with head/tail split."
  @spec truncate_chars(String.t(), non_neg_integer(), :head_tail | :tail) :: String.t()
  def truncate_chars(output, max_chars, _mode) when byte_size(output) <= max_chars do
    output
  end

  def truncate_chars(output, max_chars, :head_tail) do
    half = div(max_chars, 2)
    removed = String.length(output) - max_chars
    head = String.slice(output, 0, half)
    tail = String.slice(output, -half, half)

    head <>
      "\n\n[WARNING: Tool output was truncated. " <>
      "#{removed} characters were removed from the middle. " <>
      "The full output is available in the event stream. " <>
      "If you need to see specific parts, re-run the tool with more targeted parameters.]\n\n" <>
      tail
  end

  def truncate_chars(output, max_chars, :tail) do
    removed = String.length(output) - max_chars
    tail = String.slice(output, -max_chars, max_chars)

    "[WARNING: Tool output was truncated. First " <>
      "#{removed} characters were removed. " <>
      "The full output is available in the event stream.]\n\n" <>
      tail
  end

  @doc "Line-based truncation with head/tail split."
  @spec truncate_lines(String.t(), non_neg_integer()) :: String.t()
  def truncate_lines(output, max_lines) do
    lines = String.split(output, "\n")

    if length(lines) <= max_lines do
      output
    else
      head_count = div(max_lines, 2)
      tail_count = max_lines - head_count
      omitted = length(lines) - head_count - tail_count

      head = Enum.take(lines, head_count)
      tail = Enum.take(lines, -tail_count)

      Enum.join(head, "\n") <>
        "\n[... #{omitted} lines omitted ...]\n" <>
        Enum.join(tail, "\n")
    end
  end
end
