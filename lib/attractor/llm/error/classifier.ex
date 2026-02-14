defmodule Attractor.LLM.Error.Classifier do
  @moduledoc """
  Maps HTTP status codes and error messages to the appropriate error type.
  """

  alias Attractor.LLM.Error

  @doc """
  Create the appropriate error from an HTTP status code and response body.
  """
  @spec from_http(non_neg_integer(), map() | String.t(), String.t(), keyword()) :: Exception.t()
  def from_http(status_code, body, provider, opts \\ []) do
    message = extract_message(body)
    error_code = extract_error_code(body)
    retry_after = opts[:retry_after]
    raw = if is_map(body), do: body, else: nil

    base_attrs = [
      message: message,
      provider: provider,
      status_code: status_code,
      error_code: error_code,
      retry_after: retry_after,
      raw: raw
    ]

    {module, retryable} = classify_status(status_code, message)
    struct!(module, [{:retryable, retryable} | base_attrs])
  end

  @doc "Classify an HTTP status code into an error module and retryability."
  @spec classify_status(non_neg_integer(), String.t()) :: {module(), boolean()}
  def classify_status(status, message \\ "") do
    case status do
      400 -> classify_400(message)
      401 -> {Error.AuthenticationError, false}
      403 -> {Error.AccessDeniedError, false}
      404 -> {Error.NotFoundError, false}
      408 -> {Error.RequestTimeoutError, true}
      413 -> {Error.ContextLengthError, false}
      422 -> {Error.InvalidRequestError, false}
      429 -> {Error.RateLimitError, true}
      s when s in 500..504 -> {Error.ServerError, true}
      s when s in 505..599 -> {Error.ServerError, true}
      _ -> classify_by_message(message)
    end
  end

  # 400 can be several things, check the message
  defp classify_400(message) do
    msg = String.downcase(message)

    cond do
      String.contains?(msg, "context length") or String.contains?(msg, "too many tokens") ->
        {Error.ContextLengthError, false}

      String.contains?(msg, "content filter") or String.contains?(msg, "safety") ->
        {Error.ContentFilterError, false}

      true ->
        {Error.InvalidRequestError, false}
    end
  end

  defp classify_by_message(message) do
    msg = String.downcase(message)

    cond do
      String.contains?(msg, "not found") or String.contains?(msg, "does not exist") ->
        {Error.NotFoundError, false}

      String.contains?(msg, "unauthorized") or String.contains?(msg, "invalid key") ->
        {Error.AuthenticationError, false}

      String.contains?(msg, "context length") or String.contains?(msg, "too many tokens") ->
        {Error.ContextLengthError, false}

      String.contains?(msg, "content filter") or String.contains?(msg, "safety") ->
        {Error.ContentFilterError, false}

      true ->
        # Unknown errors default to retryable
        {Error.ServerError, true}
    end
  end

  defp extract_message(body) when is_map(body) do
    get_in(body, ["error", "message"]) ||
      get_in(body, ["error", "msg"]) ||
      Map.get(body, "message", "Unknown error")
  end

  defp extract_message(body) when is_binary(body), do: body
  defp extract_message(_), do: "Unknown error"

  defp extract_error_code(body) when is_map(body) do
    get_in(body, ["error", "code"]) ||
      get_in(body, ["error", "type"])
  end

  defp extract_error_code(_), do: nil
end
