defmodule Attractor.LLM.RetryPolicy do
  @moduledoc """
  Retry policy with exponential backoff and jitter.
  """

  @type t :: %__MODULE__{
          max_retries: non_neg_integer(),
          base_delay: float(),
          max_delay: float(),
          backoff_multiplier: float(),
          jitter: boolean(),
          on_retry: (Exception.t(), non_neg_integer(), float() -> any()) | nil
        }

  defstruct max_retries: 2,
            base_delay: 1.0,
            max_delay: 60.0,
            backoff_multiplier: 2.0,
            jitter: true,
            on_retry: nil

  @doc "Calculate the delay for a given attempt number (0-indexed)."
  @spec delay_for_attempt(t(), non_neg_integer()) :: float()
  def delay_for_attempt(%__MODULE__{} = policy, attempt) do
    delay =
      min(policy.base_delay * :math.pow(policy.backoff_multiplier, attempt), policy.max_delay)

    if policy.jitter do
      delay * (0.5 + :rand.uniform())
    else
      delay
    end
  end
end
