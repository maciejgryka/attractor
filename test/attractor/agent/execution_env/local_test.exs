defmodule Attractor.Agent.ExecutionEnv.LocalTest do
  use ExUnit.Case, async: true

  alias Attractor.Agent.ExecutionEnv.Local

  setup do
    tmp_dir = Path.join(System.tmp_dir!(), "attractor_test_#{:rand.uniform(100_000)}")
    File.mkdir_p!(tmp_dir)
    env = Local.new(working_dir: tmp_dir)

    on_exit(fn -> File.rm_rf!(tmp_dir) end)

    {:ok, env: env, tmp_dir: tmp_dir}
  end

  describe "read_file/4" do
    test "reads a file with line numbers", %{env: env, tmp_dir: tmp_dir} do
      path = Path.join(tmp_dir, "test.txt")
      File.write!(path, "line1\nline2\nline3")

      {:ok, content} = Local.read_file(env, path, nil, nil)
      assert String.contains?(content, "1 | line1")
      assert String.contains?(content, "2 | line2")
      assert String.contains?(content, "3 | line3")
    end

    test "respects offset and limit", %{env: env, tmp_dir: tmp_dir} do
      path = Path.join(tmp_dir, "test.txt")
      File.write!(path, "a\nb\nc\nd\ne")

      {:ok, content} = Local.read_file(env, path, 2, 2)
      assert String.contains?(content, "2 | b")
      assert String.contains?(content, "3 | c")
      refute String.contains?(content, "1 | a")
      refute String.contains?(content, "4 | d")
    end

    test "returns error for missing file", %{env: env} do
      {:error, msg} = Local.read_file(env, "/nonexistent/file.txt", nil, nil)
      assert String.contains?(msg, "File not found")
    end
  end

  describe "write_file/3" do
    test "creates file and directories", %{env: env, tmp_dir: tmp_dir} do
      path = Path.join([tmp_dir, "sub", "dir", "file.txt"])
      :ok = Local.write_file(env, path, "content")
      assert File.read!(path) == "content"
    end
  end

  describe "file_exists?/2" do
    test "returns true for existing file", %{env: env, tmp_dir: tmp_dir} do
      path = Path.join(tmp_dir, "exists.txt")
      File.write!(path, "")
      assert Local.file_exists?(env, path)
    end

    test "returns false for missing file", %{env: env} do
      refute Local.file_exists?(env, "/nonexistent.txt")
    end
  end

  describe "exec_command/5" do
    test "runs a command and captures output", %{env: env} do
      result = Local.exec_command(env, "echo hello", 10_000, nil, nil)
      assert result.exit_code == 0
      assert String.trim(result.stdout) == "hello"
      assert result.timed_out == false
    end

    test "captures exit code", %{env: env} do
      result = Local.exec_command(env, "exit 42", 10_000, nil, nil)
      assert result.exit_code == 42
    end

    test "handles timeout", %{env: env} do
      result = Local.exec_command(env, "sleep 30", 1_000, nil, nil)
      assert result.timed_out == true
    end
  end

  describe "glob/3" do
    test "finds files matching pattern", %{env: env, tmp_dir: tmp_dir} do
      File.write!(Path.join(tmp_dir, "a.ex"), "")
      File.write!(Path.join(tmp_dir, "b.ex"), "")
      File.write!(Path.join(tmp_dir, "c.txt"), "")

      {:ok, matches} = Local.glob(env, "*.ex", tmp_dir)
      assert length(matches) == 2
      assert Enum.all?(matches, &String.ends_with?(&1, ".ex"))
    end
  end

  describe "metadata" do
    test "working_directory/1", %{env: env, tmp_dir: tmp_dir} do
      assert Local.working_directory(env) == tmp_dir
    end

    test "platform/1", %{env: env} do
      assert Local.platform(env) in ["darwin", "linux", "windows", "unknown"]
    end
  end
end
