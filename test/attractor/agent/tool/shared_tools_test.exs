defmodule Attractor.Agent.Tool.SharedToolsTest do
  use ExUnit.Case, async: true

  alias Attractor.Agent.ExecutionEnv.Local
  alias Attractor.Agent.Tool.Shared.{ReadFile, WriteFile, EditFile, Shell, Grep, Glob}

  setup do
    tmp_dir = Path.join(System.tmp_dir!(), "attractor_tools_test_#{:rand.uniform(100_000)}")
    File.mkdir_p!(tmp_dir)
    env = Local.new(working_dir: tmp_dir)

    on_exit(fn -> File.rm_rf!(tmp_dir) end)

    {:ok, env: env, tmp_dir: tmp_dir}
  end

  describe "ReadFile" do
    test "reads a file", %{env: env, tmp_dir: tmp_dir} do
      File.write!(Path.join(tmp_dir, "read_me.txt"), "hello world")
      {:ok, content} = ReadFile.execute(%{"file_path" => Path.join(tmp_dir, "read_me.txt")}, env)
      assert String.contains?(content, "hello world")
    end

    test "returns error for missing file", %{env: env} do
      {:error, msg} = ReadFile.execute(%{"file_path" => "/nonexistent.txt"}, env)
      assert String.contains?(msg, "File not found")
    end
  end

  describe "WriteFile" do
    test "writes a file", %{env: env, tmp_dir: tmp_dir} do
      path = Path.join(tmp_dir, "written.txt")
      {:ok, msg} = WriteFile.execute(%{"file_path" => path, "content" => "test content"}, env)
      assert String.contains?(msg, "Successfully wrote")
      assert File.read!(path) == "test content"
    end
  end

  describe "EditFile" do
    test "replaces exact match", %{env: env, tmp_dir: tmp_dir} do
      path = Path.join(tmp_dir, "edit_me.txt")
      File.write!(path, "hello world\ngoodbye world")

      {:ok, msg} =
        EditFile.execute(
          %{"file_path" => path, "old_string" => "hello world", "new_string" => "hi world"},
          env
        )

      assert String.contains?(msg, "Replaced 1 occurrence")
      assert File.read!(path) == "hi world\ngoodbye world"
    end

    test "returns error when old_string not found", %{env: env, tmp_dir: tmp_dir} do
      path = Path.join(tmp_dir, "edit_me2.txt")
      File.write!(path, "hello world")

      {:error, msg} =
        EditFile.execute(
          %{"file_path" => path, "old_string" => "nonexistent", "new_string" => "x"},
          env
        )

      assert String.contains?(msg, "not found")
    end

    test "returns error when old_string matches multiple locations", %{env: env, tmp_dir: tmp_dir} do
      path = Path.join(tmp_dir, "edit_me3.txt")
      File.write!(path, "hello\nhello\nhello")

      {:error, msg} =
        EditFile.execute(
          %{"file_path" => path, "old_string" => "hello", "new_string" => "hi"},
          env
        )

      assert String.contains?(msg, "matches 3 locations")
    end

    test "replace_all replaces all occurrences", %{env: env, tmp_dir: tmp_dir} do
      path = Path.join(tmp_dir, "edit_me4.txt")
      File.write!(path, "hello\nhello\nhello")

      {:ok, msg} =
        EditFile.execute(
          %{
            "file_path" => path,
            "old_string" => "hello",
            "new_string" => "hi",
            "replace_all" => true
          },
          env
        )

      assert String.contains?(msg, "Replaced 3 occurrence")
      assert File.read!(path) == "hi\nhi\nhi"
    end
  end

  describe "Shell" do
    test "executes a command", %{env: env} do
      {:ok, output} = Shell.execute(%{"command" => "echo test"}, env, 10_000)
      assert String.contains?(output, "test")
    end

    test "reports non-zero exit code", %{env: env} do
      {:ok, output} = Shell.execute(%{"command" => "exit 1"}, env, 10_000)
      assert String.contains?(output, "Exit code: 1")
    end

    test "handles timeout", %{env: env} do
      {:ok, output} = Shell.execute(%{"command" => "sleep 30"}, env, 1_000)
      assert String.contains?(output, "timed out")
    end
  end

  describe "Glob" do
    test "finds files matching pattern", %{env: env, tmp_dir: tmp_dir} do
      File.write!(Path.join(tmp_dir, "a.ex"), "")
      File.write!(Path.join(tmp_dir, "b.ex"), "")

      {:ok, output} = Glob.execute(%{"pattern" => "*.ex"}, env)
      assert String.contains?(output, "a.ex")
      assert String.contains?(output, "b.ex")
    end

    test "returns message when no files found", %{env: env} do
      {:ok, output} = Glob.execute(%{"pattern" => "*.nonexistent"}, env)
      assert String.contains?(output, "No files found")
    end
  end
end
