defmodule Attractor.Pipeline.Handler.CodergenBackend.LlmBackend do
  @moduledoc """
  Simple Codergen backend that does a single LLM call without an agent loop or tools.

  Useful for nodes that only need text generation (planning, summarization, review)
  without needing to execute code or use tools.
  """

  alias Attractor.LLM
  alias Attractor.LLM.Client
  alias Attractor.Pipeline.State.{Context, Outcome}

  @doc """
  Run a single LLM generation call.

  Expects the pipeline context to contain:
    - `"__llm_client__"` — a started LLM Client pid (optional, will create from env if missing)

  The node's `llm_provider` and `llm_model` attributes control the provider and model.
  """
  @spec run(term(), String.t(), Context.t()) :: Outcome.t()
  def run(node, prompt, context) do
    graph_goal = Context.get(context, "graph.goal", "")

    full_prompt = build_full_prompt(prompt, graph_goal)

    model = resolve_model(node)
    provider = resolve_provider(node)

    case resolve_llm_client(context) do
      {:ok, client} ->
        do_generate(client, model, provider, full_prompt, node)

      {:error, reason} ->
        Outcome.fail("Failed to resolve LLM client: #{inspect(reason)}")
    end
  end

  defp do_generate(client, model, provider, prompt, node) do
    opts = [
      model: model,
      prompt: prompt,
      system: "You are an expert software engineer. Provide clear, concise responses.",
      provider: provider,
      client: client,
      max_retries: 2
    ]

    opts =
      case normalize_reasoning_effort(node.reasoning_effort) do
        nil -> opts
        effort -> Keyword.put(opts, :reasoning_effort, effort)
      end

    case LLM.generate(opts) do
      {:ok, result} ->
        Outcome.success(
          notes: "LLM generation completed",
          context_updates: %{
            "last_response" => String.slice(result.text || "", 0, 500)
          }
        )

      {:error, error} ->
        Outcome.fail("LLM generation failed: #{Exception.message(error)}")
    end
  end

  defp build_full_prompt(prompt, ""), do: prompt

  defp build_full_prompt(prompt, goal) do
    """
    ## Pipeline Goal
    #{goal}

    ## Task
    #{prompt}
    """
  end

  defp resolve_model(node) do
    if node.llm_model == "", do: "claude-sonnet-4-5-20250929", else: node.llm_model
  end

  defp resolve_provider(node) do
    if node.llm_provider == "", do: "anthropic", else: node.llm_provider
  end

  defp resolve_llm_client(context) do
    case Context.get(context, "__llm_client__") do
      nil -> Client.from_env()
      client -> {:ok, client}
    end
  end

  defp normalize_reasoning_effort(""), do: nil
  defp normalize_reasoning_effort(effort), do: effort
end
