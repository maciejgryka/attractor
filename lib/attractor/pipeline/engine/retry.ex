defmodule Attractor.Pipeline.Engine.Retry do
  @moduledoc """
  Retry policy and backoff logic for pipeline node execution.
  """

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.Node
  alias Attractor.Pipeline.State.Outcome

  defmodule BackoffConfig do
    @type t :: %__MODULE__{
            initial_delay_ms: pos_integer(),
            backoff_factor: float(),
            max_delay_ms: pos_integer(),
            jitter: boolean()
          }

    defstruct initial_delay_ms: 200,
              backoff_factor: 2.0,
              max_delay_ms: 60_000,
              jitter: true
  end

  defmodule RetryPolicy do
    @type t :: %__MODULE__{
            max_attempts: pos_integer(),
            backoff: BackoffConfig.t()
          }

    defstruct max_attempts: 1,
              backoff: %BackoffConfig{}
  end

  @spec build_retry_policy(Node.t(), Graph.t()) :: RetryPolicy.t()
  def build_retry_policy(%Node{} = node, %Graph{} = graph) do
    max_retries =
      if node.max_retries > 0 do
        node.max_retries
      else
        default = Map.get(graph.attrs, "default_max_retry", "0")

        case default do
          val when is_integer(val) -> val
          val when is_binary(val) -> String.to_integer(val)
          _ -> 0
        end
      end

    %RetryPolicy{
      max_attempts: max_retries + 1,
      backoff: %BackoffConfig{}
    }
  end

  @spec delay_for_attempt(pos_integer(), BackoffConfig.t()) :: non_neg_integer()
  def delay_for_attempt(attempt, %BackoffConfig{} = config) do
    delay = config.initial_delay_ms * :math.pow(config.backoff_factor, attempt - 1)
    delay = min(delay, config.max_delay_ms)

    delay =
      if config.jitter do
        jitter = 0.5 + :rand.uniform() * 1.0
        round(delay * jitter)
      else
        round(delay)
      end

    delay
  end

  @spec execute_with_retry(
          Node.t(),
          any(),
          Graph.t(),
          String.t(),
          RetryPolicy.t(),
          (Node.t(), any(), Graph.t(), String.t() -> {Outcome.t(), any()})
        ) :: {Outcome.t(), any()}
  def execute_with_retry(node, context, graph, logs_root, policy, execute_fn) do
    do_retry(node, context, graph, logs_root, policy, execute_fn, 1)
  end

  defp do_retry(node, context, graph, logs_root, policy, execute_fn, attempt) do
    try do
      {outcome, new_context} = execute_fn.(node, context, graph, logs_root)

      cond do
        outcome.status in [:success, :partial_success] ->
          {outcome, new_context}

        outcome.status == :retry && attempt < policy.max_attempts ->
          delay = delay_for_attempt(attempt, policy.backoff)
          Process.sleep(delay)
          do_retry(node, new_context, graph, logs_root, policy, execute_fn, attempt + 1)

        outcome.status == :retry && attempt >= policy.max_attempts ->
          if node.allow_partial do
            {Outcome.new(:partial_success, notes: "retries exhausted, partial accepted"),
             new_context}
          else
            {Outcome.fail("max retries exceeded"), new_context}
          end

        outcome.status == :fail ->
          {outcome, new_context}

        true ->
          {outcome, new_context}
      end
    rescue
      e ->
        if attempt < policy.max_attempts do
          delay = delay_for_attempt(attempt, policy.backoff)
          Process.sleep(delay)
          do_retry(node, context, graph, logs_root, policy, execute_fn, attempt + 1)
        else
          {Outcome.fail(Exception.message(e)), context}
        end
    end
  end
end
