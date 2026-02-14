defmodule Attractor.LLM.Error do
  @moduledoc """
  Base error and full error hierarchy for the LLM SDK.
  """

  defmodule SDKError do
    @moduledoc "Base error for all LLM SDK errors."
    defexception [:message, :cause]

    @type t :: %__MODULE__{message: String.t(), cause: Exception.t() | nil}
  end

  defmodule ProviderError do
    @moduledoc "Base error for errors from the LLM provider."
    defexception [
      :message,
      :cause,
      :provider,
      :status_code,
      :error_code,
      :retryable,
      :retry_after,
      :raw
    ]

    @type t :: %__MODULE__{
            message: String.t(),
            cause: Exception.t() | nil,
            provider: String.t() | nil,
            status_code: non_neg_integer() | nil,
            error_code: String.t() | nil,
            retryable: boolean(),
            retry_after: float() | nil,
            raw: map() | nil
          }
  end

  defmodule AuthenticationError do
    @moduledoc "401: invalid API key, expired token."
    defexception [
      :message,
      :cause,
      :provider,
      :status_code,
      :error_code,
      :retryable,
      :retry_after,
      :raw
    ]

    @type t :: %__MODULE__{
            message: String.t(),
            provider: String.t() | nil,
            status_code: non_neg_integer() | nil,
            retryable: boolean()
          }
  end

  defmodule AccessDeniedError do
    @moduledoc "403: insufficient permissions."
    defexception [
      :message,
      :cause,
      :provider,
      :status_code,
      :error_code,
      :retryable,
      :retry_after,
      :raw
    ]
  end

  defmodule NotFoundError do
    @moduledoc "404: model not found, endpoint not found."
    defexception [
      :message,
      :cause,
      :provider,
      :status_code,
      :error_code,
      :retryable,
      :retry_after,
      :raw
    ]
  end

  defmodule InvalidRequestError do
    @moduledoc "400/422: malformed request, invalid parameters."
    defexception [
      :message,
      :cause,
      :provider,
      :status_code,
      :error_code,
      :retryable,
      :retry_after,
      :raw
    ]
  end

  defmodule RateLimitError do
    @moduledoc "429: rate limit exceeded."
    defexception [
      :message,
      :cause,
      :provider,
      :status_code,
      :error_code,
      :retryable,
      :retry_after,
      :raw
    ]
  end

  defmodule ServerError do
    @moduledoc "500-599: provider internal error."
    defexception [
      :message,
      :cause,
      :provider,
      :status_code,
      :error_code,
      :retryable,
      :retry_after,
      :raw
    ]
  end

  defmodule ContentFilterError do
    @moduledoc "Response blocked by safety filter."
    defexception [
      :message,
      :cause,
      :provider,
      :status_code,
      :error_code,
      :retryable,
      :retry_after,
      :raw
    ]
  end

  defmodule ContextLengthError do
    @moduledoc "Input + output exceeds context window."
    defexception [
      :message,
      :cause,
      :provider,
      :status_code,
      :error_code,
      :retryable,
      :retry_after,
      :raw
    ]
  end

  defmodule QuotaExceededError do
    @moduledoc "Billing/usage quota exhausted."
    defexception [
      :message,
      :cause,
      :provider,
      :status_code,
      :error_code,
      :retryable,
      :retry_after,
      :raw
    ]
  end

  defmodule RequestTimeoutError do
    @moduledoc "Request or stream timed out."
    defexception [:message, :cause]
  end

  defmodule AbortError do
    @moduledoc "Request cancelled via abort signal."
    defexception [:message, :cause]
  end

  defmodule NetworkError do
    @moduledoc "Network-level failure."
    defexception [:message, :cause]
  end

  defmodule StreamError do
    @moduledoc "Error during stream consumption."
    defexception [:message, :cause]
  end

  defmodule InvalidToolCallError do
    @moduledoc "Tool call arguments failed validation."
    defexception [:message, :cause, :tool_name, :tool_call_id]
  end

  defmodule NoObjectGeneratedError do
    @moduledoc "Structured output parsing/validation failed."
    defexception [:message, :cause, :text, :schema]
  end

  defmodule ConfigurationError do
    @moduledoc "SDK misconfiguration (missing provider, etc.)."
    defexception [:message, :cause]
  end

  defmodule UnsupportedToolChoiceError do
    @moduledoc "Provider does not support the requested tool choice mode."
    defexception [:message, :cause, :provider, :mode]
  end
end
