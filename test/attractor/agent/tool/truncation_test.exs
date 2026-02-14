defmodule Attractor.Agent.Tool.TruncationTest do
  use ExUnit.Case, async: true

  alias Attractor.Agent.Tool.Truncation

  describe "truncate_chars/3" do
    test "returns output unchanged when under limit" do
      output = "short output"
      assert Truncation.truncate_chars(output, 1000, :head_tail) == output
    end

    test "head_tail mode splits output and inserts warning" do
      output = String.duplicate("x", 1000)
      result = Truncation.truncate_chars(output, 100, :head_tail)
      assert String.contains?(result, "[WARNING: Tool output was truncated.")
      assert String.contains?(result, "characters were removed from the middle")
    end

    test "tail mode keeps end and inserts warning at start" do
      output = String.duplicate("x", 1000)
      result = Truncation.truncate_chars(output, 100, :tail)
      assert String.starts_with?(result, "[WARNING: Tool output was truncated.")
      assert String.contains?(result, "characters were removed")
    end
  end

  describe "truncate_lines/2" do
    test "returns output unchanged when under limit" do
      output = "line1\nline2\nline3"
      assert Truncation.truncate_lines(output, 10) == output
    end

    test "splits lines with omission marker" do
      lines = Enum.map(1..100, &"line #{&1}")
      output = Enum.join(lines, "\n")
      result = Truncation.truncate_lines(output, 10)
      assert String.contains?(result, "[... ")
      assert String.contains?(result, "lines omitted ...]")
      assert String.contains?(result, "line 1")
      assert String.contains?(result, "line 100")
    end
  end

  describe "truncate/4 (full pipeline)" do
    test "character truncation runs first, then line truncation" do
      # Create output with many long lines
      output =
        Enum.map_join(1..1000, "\n", fn i -> "line #{i}: #{String.duplicate("x", 100)}" end)

      result = Truncation.truncate(output, "shell")

      # Should be char-truncated and then line-truncated
      assert byte_size(result) < byte_size(output)
    end

    test "uses correct defaults per tool" do
      # read_file has 50k limit
      large = String.duplicate("x", 60_000)
      result = Truncation.truncate(large, "read_file")
      assert String.contains?(result, "[WARNING:")

      # write_file has 1k limit
      medium = String.duplicate("x", 2000)
      result = Truncation.truncate(medium, "write_file")
      assert String.contains?(result, "[WARNING:")
    end
  end
end
