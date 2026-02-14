defmodule Attractor.Agent.ExecutionEnv.EnvFilterTest do
  use ExUnit.Case, async: true

  alias Attractor.Agent.ExecutionEnv.EnvFilter

  test "filter(:inherit_all) excludes sensitive variables" do
    # Set a sensitive env var for the test
    System.put_env("TEST_API_KEY", "secret")
    System.put_env("TEST_NORMAL_VAR", "normal")

    filtered = EnvFilter.filter(:inherit_all)
    keys = Enum.map(filtered, fn {k, _v} -> k end)

    refute "TEST_API_KEY" in keys
    assert "TEST_NORMAL_VAR" in keys

    System.delete_env("TEST_API_KEY")
    System.delete_env("TEST_NORMAL_VAR")
  end

  test "filter(:inherit_none) only returns PATH" do
    filtered = EnvFilter.filter(:inherit_none)
    keys = Enum.map(filtered, fn {k, _v} -> k end)
    assert "PATH" in keys or keys == []
    assert length(keys) <= 1
  end

  test "filter(:inherit_core) returns core system variables" do
    filtered = EnvFilter.filter(:inherit_core)
    keys = Enum.map(filtered, fn {k, _v} -> k end)

    # PATH and HOME should typically be present
    if System.get_env("PATH"), do: assert("PATH" in keys)
    if System.get_env("HOME"), do: assert("HOME" in keys)
  end
end
