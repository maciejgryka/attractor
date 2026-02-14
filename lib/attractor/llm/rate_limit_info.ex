defmodule Attractor.LLM.RateLimitInfo do
  @moduledoc """
  Rate limit metadata from provider response headers.
  """

  @type t :: %__MODULE__{
          requests_remaining: non_neg_integer() | nil,
          requests_limit: non_neg_integer() | nil,
          tokens_remaining: non_neg_integer() | nil,
          tokens_limit: non_neg_integer() | nil,
          reset_at: DateTime.t() | nil
        }

  defstruct [:requests_remaining, :requests_limit, :tokens_remaining, :tokens_limit, :reset_at]
end
