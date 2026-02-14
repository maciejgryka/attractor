defmodule Attractor.LLM.Provider.Util.Retry do
  @moduledoc """
  Retry with exponential backoff and jitter. Used by the high-level API (Layer 4).
  Provider adapters do NOT retry by default.
  """

  alias Attractor.LLM.RetryPolicy

  @doc """
  Execute a function with retry according to the given policy.
  The function should return `{:ok, result}` or `{:error, exception}`.
  """
  @spec with_retry((-> {:ok, any()} | {:error, Exception.t()}), RetryPolicy.t()) ::
          {:ok, any()} | {:error, Exception.t()}
  def with_retry(fun, %RetryPolicy{} = policy) do
    do_retry(fun, policy, 0)
  end

  defp do_retry(fun, policy, attempt) do
    case fun.() do
      {:ok, result} ->
        {:ok, result}

      {:error, error} ->
        if attempt < policy.max_retries and retryable?(error) do
          delay = calculate_delay(policy, error, attempt)

          if delay != :abort do
            if policy.on_retry, do: policy.on_retry.(error, attempt, delay)
            Process.sleep(round(delay * 1000))
            do_retry(fun, policy, attempt + 1)
          else
            {:error, error}
          end
        else
          {:error, error}
        end
    end
  end

  defp retryable?(%{retryable: true}), do: true
  defp retryable?(%Attractor.LLM.Error.RateLimitError{}), do: true
  defp retryable?(%Attractor.LLM.Error.ServerError{}), do: true
  defp retryable?(%Attractor.LLM.Error.NetworkError{}), do: true
  defp retryable?(%Attractor.LLM.Error.StreamError{}), do: true
  defp retryable?(_), do: false

  defp calculate_delay(policy, error, attempt) do
    # If provider gave a retry-after, use it (if within max_delay)
    retry_after = Map.get(error, :retry_after, nil)

    if retry_after && retry_after > policy.max_delay do
      :abort
    else
      retry_after || RetryPolicy.delay_for_attempt(policy, attempt)
    end
  end
end
