defmodule Attractor.LLM.Error.ClassifierTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.Error
  alias Attractor.LLM.Error.Classifier

  describe "from_http/4" do
    test "400 -> InvalidRequestError (non-retryable)" do
      error = Classifier.from_http(400, %{"error" => %{"message" => "bad request"}}, "openai")
      assert %Error.InvalidRequestError{} = error
      assert error.retryable == false
      assert error.status_code == 400
    end

    test "401 -> AuthenticationError" do
      error = Classifier.from_http(401, %{"error" => %{"message" => "invalid key"}}, "anthropic")
      assert %Error.AuthenticationError{} = error
      assert error.retryable == false
    end

    test "403 -> AccessDeniedError" do
      error = Classifier.from_http(403, %{"error" => %{"message" => "forbidden"}}, "openai")
      assert %Error.AccessDeniedError{} = error
      assert error.retryable == false
    end

    test "404 -> NotFoundError" do
      error = Classifier.from_http(404, %{"error" => %{"message" => "not found"}}, "openai")
      assert %Error.NotFoundError{} = error
      assert error.retryable == false
    end

    test "413 -> ContextLengthError" do
      error = Classifier.from_http(413, %{"error" => %{"message" => "too large"}}, "openai")
      assert %Error.ContextLengthError{} = error
      assert error.retryable == false
    end

    test "429 -> RateLimitError (retryable)" do
      error =
        Classifier.from_http(429, %{"error" => %{"message" => "rate limited"}}, "openai",
          retry_after: 2.0
        )

      assert %Error.RateLimitError{} = error
      assert error.retryable == true
      assert error.retry_after == 2.0
    end

    test "500 -> ServerError (retryable)" do
      error = Classifier.from_http(500, %{"error" => %{"message" => "internal error"}}, "openai")
      assert %Error.ServerError{} = error
      assert error.retryable == true
    end

    test "502 -> ServerError (retryable)" do
      error = Classifier.from_http(502, %{"error" => %{"message" => "bad gateway"}}, "gemini")
      assert %Error.ServerError{} = error
      assert error.retryable == true
    end

    test "400 with context length message -> ContextLengthError" do
      error =
        Classifier.from_http(
          400,
          %{"error" => %{"message" => "context length exceeded"}},
          "openai"
        )

      assert %Error.ContextLengthError{} = error
    end

    test "400 with content filter message -> ContentFilterError" do
      error =
        Classifier.from_http(
          400,
          %{"error" => %{"message" => "content filter triggered"}},
          "openai"
        )

      assert %Error.ContentFilterError{} = error
    end

    test "extracts error_code from body" do
      error =
        Classifier.from_http(
          400,
          %{"error" => %{"message" => "bad", "type" => "invalid_request_error"}},
          "openai"
        )

      assert error.error_code == "invalid_request_error"
    end

    test "handles string body" do
      error = Classifier.from_http(500, "Internal Server Error", "openai")
      assert %Error.ServerError{} = error
      assert error.message == "Internal Server Error"
    end
  end

  describe "classify_status/2" do
    test "returns correct module and retryability" do
      assert {Error.AuthenticationError, false} = Classifier.classify_status(401)
      assert {Error.RateLimitError, true} = Classifier.classify_status(429)
      assert {Error.ServerError, true} = Classifier.classify_status(503)
      assert {Error.NotFoundError, false} = Classifier.classify_status(404)
    end
  end
end
