defmodule Attractor.Pipeline.Handler.CodergenBackend.LlmBackendTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.{ContentPart, FinishReason, Message, Response, Usage}
  alias Attractor.Pipeline.Graph.Node
  alias Attractor.Pipeline.Handler.CodergenBackend.LlmBackend
  alias Attractor.Pipeline.State.{Context, Outcome}

  setup do
    tmp_dir = Path.join(System.tmp_dir!(), "llm_backend_test_#{:rand.uniform(100_000)}")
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
          "prompt" => "Summarize the plan",
          "llm_provider" => "",
          "llm_model" => ""
        },
        attrs
      )
    )
  end

  defp make_context(opts \\ %{}) do
    response =
      Map.get(opts, :mock_response, build_text_response("This is the summary of the plan."))

    # Start a mock LLM Client
    mock_provider = {MockLlmProvider, %{response: response}}

    {:ok, client} =
      Attractor.LLM.Client.start_link(
        providers: %{
          "anthropic" => mock_provider,
          "openai" => mock_provider,
          "gemini" => mock_provider
        },
        default_provider: "anthropic"
      )

    base = %{
      "__llm_client__" => client,
      "graph.goal" => Map.get(opts, :goal, "Build a test app")
    }

    Context.new(Map.merge(base, Map.drop(opts, [:mock_response, :goal])))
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
      usage: %Usage{input_tokens: 50, output_tokens: 30, total_tokens: 80}
    }
  end

  describe "run/3" do
    test "returns success outcome for normal completion" do
      node = make_node()
      context = make_context()

      outcome = LlmBackend.run(node, "Summarize the plan", context)

      assert %Outcome{status: :success} = outcome
      assert outcome.notes == "LLM generation completed"
    end

    test "includes last_response in context_updates" do
      node = make_node()
      context = make_context()

      outcome = LlmBackend.run(node, "Summarize", context)

      assert %Outcome{status: :success} = outcome
      assert String.contains?(outcome.context_updates["last_response"], "summary of the plan")
    end

    test "uses goal in prompt when present" do
      node = make_node()
      context = make_context(%{goal: "My special goal"})

      outcome = LlmBackend.run(node, "Do the thing", context)

      assert %Outcome{status: :success} = outcome
    end

    test "handles empty goal" do
      node = make_node()
      context = make_context(%{goal: ""})

      outcome = LlmBackend.run(node, "Just summarize", context)

      assert %Outcome{status: :success} = outcome
    end

    test "uses default model and provider when node has empty values" do
      node = make_node(%{"llm_provider" => "", "llm_model" => ""})
      context = make_context()

      outcome = LlmBackend.run(node, "test", context)

      assert %Outcome{status: :success} = outcome
    end

    test "uses node-specified provider" do
      node = make_node(%{"llm_provider" => "openai", "llm_model" => "gpt-4"})
      context = make_context()

      outcome = LlmBackend.run(node, "test", context)

      assert %Outcome{status: :success} = outcome
    end

    test "returns fail outcome when LLM returns error" do
      error_provider = {MockLlmErrorProvider, %{}}

      {:ok, client} =
        Attractor.LLM.Client.start_link(
          providers: %{"anthropic" => error_provider},
          default_provider: "anthropic"
        )

      context = Context.new(%{"__llm_client__" => client, "graph.goal" => ""})
      node = make_node()

      outcome = LlmBackend.run(node, "test", context)

      assert %Outcome{status: :fail} = outcome
      assert String.contains?(outcome.failure_reason, "LLM generation failed")
    end

    test "truncates last_response to 500 chars" do
      long_text = String.duplicate("x", 1000)
      response = build_text_response(long_text)
      node = make_node()
      context = make_context(%{mock_response: response})

      outcome = LlmBackend.run(node, "test", context)

      assert %Outcome{status: :success} = outcome
      assert String.length(outcome.context_updates["last_response"]) <= 500
    end
  end
end

defmodule MockLlmProvider do
  @moduledoc false

  def complete(%{response: response}, _request) do
    {:ok, response}
  end

  def stream(%{response: _response}, _request) do
    {:error, :not_implemented}
  end
end

defmodule MockLlmErrorProvider do
  @moduledoc false

  def complete(_config, _request) do
    {:error, %RuntimeError{message: "API error: rate limited"}}
  end

  def stream(_config, _request) do
    {:error, %RuntimeError{message: "API error: rate limited"}}
  end
end
