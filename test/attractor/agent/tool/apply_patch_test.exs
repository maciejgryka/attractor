defmodule Attractor.Agent.Tool.OpenAI.ApplyPatchTest do
  use ExUnit.Case, async: true

  alias Attractor.Agent.Tool.OpenAI.ApplyPatch
  alias Attractor.Agent.ExecutionEnv.Local

  setup do
    tmp_dir = Path.join(System.tmp_dir!(), "attractor_patch_test_#{:rand.uniform(100_000)}")
    File.mkdir_p!(tmp_dir)
    env = Local.new(working_dir: tmp_dir)

    on_exit(fn -> File.rm_rf!(tmp_dir) end)

    {:ok, env: env, tmp_dir: tmp_dir}
  end

  test "add file creates a new file", %{env: env, tmp_dir: tmp_dir} do
    patch = """
    *** Begin Patch
    *** Add File: #{tmp_dir}/new_file.py
    +def greet(name):
    +    return f"Hello, {name}!"
    *** End Patch
    """

    {:ok, result} = ApplyPatch.execute(%{"patch" => patch}, env)
    assert String.contains?(result, "Created")
    assert File.exists?(Path.join(tmp_dir, "new_file.py"))

    content = File.read!(Path.join(tmp_dir, "new_file.py"))
    assert String.contains?(content, "def greet(name)")
  end

  test "delete file removes a file", %{env: env, tmp_dir: tmp_dir} do
    path = Path.join(tmp_dir, "to_delete.txt")
    File.write!(path, "goodbye")

    patch = """
    *** Begin Patch
    *** Delete File: #{path}
    *** End Patch
    """

    {:ok, result} = ApplyPatch.execute(%{"patch" => patch}, env)
    assert String.contains?(result, "Deleted")
    refute File.exists?(path)
  end

  test "update file applies hunks", %{env: env, tmp_dir: tmp_dir} do
    path = Path.join(tmp_dir, "update_me.py")

    File.write!(path, """
    def main():
        print("Hello")
        return 0
    """)

    patch = """
    *** Begin Patch
    *** Update File: #{path}
    @@ def main():
     def main():
         print("Hello")
    -    return 0
    +    print("World")
    +    return 1
    *** End Patch
    """

    {:ok, result} = ApplyPatch.execute(%{"patch" => patch}, env)
    assert String.contains?(result, "Updated")

    content = File.read!(path)
    assert String.contains?(content, "print(\"World\")")
    assert String.contains?(content, "return 1")
    refute String.contains?(content, "return 0")
  end

  test "returns error for invalid patch format", %{env: env} do
    {:error, msg} = ApplyPatch.execute(%{"patch" => "not a patch"}, env)
    assert String.contains?(msg, "Patch must start with")
  end

  test "returns error for missing file in update", %{env: env} do
    patch = """
    *** Begin Patch
    *** Update File: /nonexistent/file.txt
    @@ some context
     some line
    -old line
    +new line
    *** End Patch
    """

    {:error, msg} = ApplyPatch.execute(%{"patch" => patch}, env)
    assert String.contains?(msg, "File not found")
  end
end
