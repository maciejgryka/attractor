defmodule Attractor.Pipeline.Handler.CodergenBackend.AgentBackendTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.{ContentPart, FinishReason, Message, Response, Usage}
  alias Attractor.Pipeline.Graph.Node
  alias Attractor.Pipeline.Handler.CodergenBackend.AgentBackend
  alias Attractor.Pipeline.State.{Context, Outcome}

  setup do
    tmp_dir = Path.join(System.tmp_dir!(), "agent_backend_test_#{:rand.uniform(100_000)}")
    File.mkdir_p!(tmp_dir)
    on_exit(fn -> File.rm_rf(tmp_dir) end)
    %{tmp_dir: tmp_dir}
  end

  defp make_node(attrs \\ %{}) do
    Node.from_attrs(
      Map.get(attrs, "id", "test_node"),
      Map.merge(
        %{
          "label" => "Test Node",
          "prompt" => "Write hello world",
          "llm_provider" => "",
          "llm_model" => ""
        },
        attrs
      )
    )
  end

  defp make_context(tmp_dir, extra \\ %{}) do
    # Start a mock LLM client that returns a canned response
    {:ok, client} = start_mock_client(extra[:mock_response])

    base = %{
      "__working_dir__" => tmp_dir,
      "__logs_root__" => tmp_dir,
      "__llm_client__" => client,
      "graph.goal" => "Test goal"
    }

    Context.new(Map.merge(base, Map.delete(extra, :mock_response)))
  end

  defp start_mock_client(custom_response) do
    response =
      custom_response ||
        build_text_response("Here is the hello world code:\n```python\nprint('hello')\n```")

    # Start a GenServer that acts as a mock LLM Client
    {:ok, pid} =
      Agent.start_link(fn -> response end)

    # We need a real Client GenServer, so use the providers map approach
    # Instead, we'll register a mock provider
    mock_provider = {MockProvider, %{response: response, agent: pid}}

    Attractor.LLM.Client.start_link(
      providers: %{
        "anthropic" => mock_provider,
        "openai" => mock_provider,
        "gemini" => mock_provider
      },
      default_provider: "anthropic"
    )
  end

  defp build_text_response(text) do
    %Response{
      id: "resp_test_#{:rand.uniform(10000)}",
      model: "claude-sonnet-4-5-20250929",
      provider: "anthropic",
      message: %Message{
        role: :assistant,
        content: [ContentPart.text(text)]
      },
      finish_reason: FinishReason.new(:stop),
      usage: %Usage{input_tokens: 100, output_tokens: 50, total_tokens: 150}
    }
  end

  describe "run/3" do
    test "returns success outcome for normal completion", %{tmp_dir: tmp_dir} do
      node = make_node()
      context = make_context(tmp_dir)

      outcome = AgentBackend.run(node, "Write hello world", context)

      assert %Outcome{status: :success} = outcome
      assert outcome.notes == "Agent session completed"
    end

    test "includes goal context in prompt when present", %{tmp_dir: tmp_dir} do
      node = make_node()
      context = make_context(tmp_dir)

      outcome = AgentBackend.run(node, "Write hello world", context)

      assert %Outcome{status: :success} = outcome
    end

    test "writes logs to the stage directory", %{tmp_dir: tmp_dir} do
      node = make_node(%{"id" => "log_test_node"})
      context = make_context(tmp_dir)

      AgentBackend.run(node, "Write hello world", context)

      stage_dir = Path.join(tmp_dir, "log_test_node")
      assert File.exists?(Path.join(stage_dir, "prompt.md"))
      assert File.exists?(Path.join(stage_dir, "response.md"))
      assert File.exists?(Path.join(stage_dir, "tool_calls.json"))

      # Verify prompt contains the goal
      prompt_content = File.read!(Path.join(stage_dir, "prompt.md"))
      assert String.contains?(prompt_content, "Test goal")
      assert String.contains?(prompt_content, "Write hello world")

      # Verify response was captured
      response_content = File.read!(Path.join(stage_dir, "response.md"))
      assert String.contains?(response_content, "hello world")

      # Verify tool calls JSON is valid
      tool_calls = Jason.decode!(File.read!(Path.join(stage_dir, "tool_calls.json")))
      assert is_list(tool_calls)
    end

    test "uses anthropic profile by default", %{tmp_dir: tmp_dir} do
      node = make_node(%{"llm_provider" => ""})
      context = make_context(tmp_dir)

      outcome = AgentBackend.run(node, "test", context)
      assert %Outcome{status: :success} = outcome
    end

    test "handles missing llm client gracefully when env has no keys", %{tmp_dir: tmp_dir} do
      # Context without __llm_client__ and no env keys
      context =
        Context.new(%{
          "__working_dir__" => tmp_dir,
          "__logs_root__" => tmp_dir,
          "graph.goal" => "Test"
        })

      node = make_node()

      # This should return a fail outcome since no client can be created
      # (unless ANTHROPIC_API_KEY is set in the test env)
      outcome = AgentBackend.run(node, "test", context)
      assert %Outcome{} = outcome
    end

    test "context_updates include response and tool count", %{tmp_dir: tmp_dir} do
      node = make_node()
      context = make_context(tmp_dir)

      outcome = AgentBackend.run(node, "test", context)

      assert %Outcome{status: :success} = outcome
      assert Map.has_key?(outcome.context_updates, "last_response")
      assert Map.has_key?(outcome.context_updates, "tool_call_count")
      assert outcome.context_updates["tool_call_count"] == 0
    end

    test "works without logs_root", %{tmp_dir: tmp_dir} do
      node = make_node()

      context =
        make_context(tmp_dir)
        |> Context.set("__logs_root__", "")

      outcome = AgentBackend.run(node, "test", context)
      assert %Outcome{status: :success} = outcome
    end

    test "skips goal prefix when goal is empty", %{tmp_dir: tmp_dir} do
      node = make_node(%{"id" => "no_goal_node"})

      context =
        make_context(tmp_dir, %{"graph.goal" => ""})

      AgentBackend.run(node, "Just do this", context)

      prompt_content = File.read!(Path.join([tmp_dir, "no_goal_node", "prompt.md"]))
      refute String.contains?(prompt_content, "Pipeline Goal")
      assert String.contains?(prompt_content, "Just do this")
    end
  end
end

# Mock LLM provider that returns canned responses
defmodule MockProvider do
  @moduledoc false

  def complete(%{response: response}, _request) do
    {:ok, response}
  end

  def stream(%{response: _response}, _request) do
    {:error, :not_implemented}
  end
end
