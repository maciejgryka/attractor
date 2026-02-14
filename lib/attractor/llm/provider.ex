defmodule Attractor.LLM.Provider do
  @moduledoc """
  Behaviour that every provider adapter must implement.

  Adapters are stateless modules. Configuration is passed as a config struct
  to `complete/2` and `stream/2` (like Ecto adapters).
  """

  alias Attractor.LLM.{Request, Response}

  @doc "The provider name (e.g., \"openai\", \"anthropic\", \"gemini\")."
  @callback name() :: String.t()

  @doc """
  Send a request and block until the model finishes. Returns the full response.
  Does NOT retry automatically.
  """
  @callback complete(config :: map(), request :: Request.t()) ::
              {:ok, Response.t()} | {:error, Exception.t()}

  @doc """
  Send a request and return a lazy enumerable of StreamEvent structs.
  Uses Stream.resource/3 under the hood.
  """
  @callback stream(config :: map(), request :: Request.t()) ::
              {:ok, Enumerable.t()} | {:error, Exception.t()}
end
