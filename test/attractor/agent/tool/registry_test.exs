defmodule Attractor.Agent.Tool.RegistryTest do
  use ExUnit.Case, async: true

  alias Attractor.Agent.Tool.{Definition, RegisteredTool, Registry}

  setup do
    registry = Registry.new()

    tool =
      RegisteredTool.new(
        Definition.new("test_tool", "A test tool", %{
          "type" => "object",
          "properties" => %{}
        }),
        fn _args, _env -> {:ok, "result"} end
      )

    {:ok, registry: registry, tool: tool}
  end

  test "new/0 creates empty registry", %{registry: registry} do
    assert Registry.names(registry) == []
    assert Registry.definitions(registry) == []
  end

  test "register/2 adds a tool", %{registry: registry, tool: tool} do
    updated = Registry.register(registry, tool)
    assert Registry.names(updated) == ["test_tool"]
    assert Registry.get(updated, "test_tool") == tool
  end

  test "register/2 replaces on collision", %{registry: registry, tool: tool} do
    override =
      RegisteredTool.new(
        Definition.new("test_tool", "Override", %{"type" => "object", "properties" => %{}}),
        fn _args, _env -> {:ok, "override"} end
      )

    updated =
      registry
      |> Registry.register(tool)
      |> Registry.register(override)

    assert Registry.get(updated, "test_tool").definition.description == "Override"
  end

  test "unregister/2 removes a tool", %{registry: registry, tool: tool} do
    updated =
      registry
      |> Registry.register(tool)
      |> Registry.unregister("test_tool")

    assert Registry.get(updated, "test_tool") == nil
    assert Registry.names(updated) == []
  end

  test "definitions/1 returns sorted definitions", %{registry: registry} do
    tool_a =
      RegisteredTool.new(
        Definition.new("alpha", "A", %{"type" => "object", "properties" => %{}}),
        fn _, _ -> {:ok, ""} end
      )

    tool_b =
      RegisteredTool.new(
        Definition.new("beta", "B", %{"type" => "object", "properties" => %{}}),
        fn _, _ -> {:ok, ""} end
      )

    updated = registry |> Registry.register(tool_b) |> Registry.register(tool_a)
    defs = Registry.definitions(updated)
    assert [%{name: "alpha"}, %{name: "beta"}] = defs
  end
end
