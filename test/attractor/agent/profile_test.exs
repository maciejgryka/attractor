defmodule Attractor.Agent.ProfileTest do
  use ExUnit.Case, async: true

  alias Attractor.Agent.Profile.{Anthropic, OpenAI, Gemini}

  describe "Anthropic profile" do
    test "has correct tool set" do
      profile = Anthropic.new()
      names = Anthropic.tool_registry(profile) |> Attractor.Agent.Tool.Registry.names()

      assert "read_file" in names
      assert "write_file" in names
      assert "edit_file" in names
      assert "shell" in names
      assert "grep" in names
      assert "glob" in names

      # Should NOT have OpenAI-specific tools
      refute "apply_patch" in names
    end

    test "returns anthropic as id" do
      assert Anthropic.id(Anthropic.new()) == "anthropic"
    end

    test "supports 120s default command timeout" do
      assert Anthropic.default_command_timeout_ms(Anthropic.new()) == 120_000
    end

    test "project_doc_patterns includes CLAUDE.md" do
      patterns = Anthropic.project_doc_patterns(Anthropic.new())
      assert "CLAUDE.md" in patterns
      assert "AGENTS.md" in patterns
    end
  end

  describe "OpenAI profile" do
    test "has apply_patch tool" do
      profile = OpenAI.new()
      names = OpenAI.tool_registry(profile) |> Attractor.Agent.Tool.Registry.names()

      assert "apply_patch" in names
      assert "read_file" in names
      assert "shell" in names

      # Should NOT have Anthropic-specific edit_file
      refute "edit_file" in names
    end

    test "returns openai as id" do
      assert OpenAI.id(OpenAI.new()) == "openai"
    end

    test "10s default command timeout" do
      assert OpenAI.default_command_timeout_ms(OpenAI.new()) == 10_000
    end
  end

  describe "Gemini profile" do
    test "has gemini-specific tools" do
      profile = Gemini.new()
      names = Gemini.tool_registry(profile) |> Attractor.Agent.Tool.Registry.names()

      assert "read_many_files" in names
      assert "list_dir" in names
      assert "edit_file" in names
      assert "read_file" in names
    end

    test "returns gemini as id" do
      assert Gemini.id(Gemini.new()) == "gemini"
    end

    test "project_doc_patterns includes GEMINI.md" do
      patterns = Gemini.project_doc_patterns(Gemini.new())
      assert "GEMINI.md" in patterns
      assert "AGENTS.md" in patterns
    end
  end

  describe "custom tools" do
    test "can register custom tools on a profile" do
      custom =
        Attractor.Agent.Tool.RegisteredTool.new(
          Attractor.Agent.Tool.Definition.new("custom_tool", "Custom", %{
            "type" => "object",
            "properties" => %{}
          }),
          fn _args, _env -> {:ok, "custom result"} end
        )

      profile = Anthropic.new(custom_tools: [custom])
      names = Anthropic.tool_registry(profile) |> Attractor.Agent.Tool.Registry.names()
      assert "custom_tool" in names
    end

    test "custom tool overrides profile default" do
      custom =
        Attractor.Agent.Tool.RegisteredTool.new(
          Attractor.Agent.Tool.Definition.new("read_file", "Custom read", %{
            "type" => "object",
            "properties" => %{}
          }),
          fn _args, _env -> {:ok, "custom"} end
        )

      profile = Anthropic.new(custom_tools: [custom])
      reg = Anthropic.tool_registry(profile)
      tool = Attractor.Agent.Tool.Registry.get(reg, "read_file")
      assert tool.definition.description == "Custom read"
    end
  end
end
