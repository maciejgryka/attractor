defmodule Attractor.LLM.Middleware do
  @moduledoc """
  Middleware composition for the LLM Client.

  Middleware wraps provider calls and can inspect or modify requests,
  inspect or modify responses, and perform side effects.

  Middleware is a function `(request, next) -> response` where `next`
  is a function `(request) -> response`.
  """

  alias Attractor.LLM.Request

  @type next_fn :: (Request.t() -> {:ok, any()} | {:error, Exception.t()})
  @type middleware_fn :: (Request.t(), next_fn() -> {:ok, any()} | {:error, Exception.t()})

  @doc """
  Compose a list of middleware functions into a single wrapper around a base function.
  Middleware runs in registration order for request phase, reverse for response phase.
  """
  @spec compose([middleware_fn()], next_fn()) :: next_fn()
  def compose([], base_fn), do: base_fn

  def compose(middleware_list, base_fn) do
    # Build the chain from inside out (last middleware wraps the base)
    Enum.reduce(Enum.reverse(middleware_list), base_fn, fn middleware, next ->
      fn request -> middleware.(request, next) end
    end)
  end
end
