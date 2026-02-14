defmodule Attractor.LLM.Response do
  @moduledoc """
  The unified response from a provider. Includes convenience accessors for
  text, tool_calls, and reasoning content.
  """

  alias Attractor.LLM.{Message, FinishReason, Usage, Warning, RateLimitInfo}

  @type t :: %__MODULE__{
          id: String.t(),
          model: String.t(),
          provider: String.t(),
          message: Message.t(),
          finish_reason: FinishReason.t(),
          usage: Usage.t(),
          raw: map() | nil,
          warnings: [Warning.t()],
          rate_limit: RateLimitInfo.t() | nil
        }

  @enforce_keys [:id, :model, :provider, :message, :finish_reason, :usage]
  defstruct [
    :id,
    :model,
    :provider,
    :message,
    :finish_reason,
    :usage,
    :raw,
    :rate_limit,
    warnings: []
  ]

  @doc "Concatenated text from all text content parts."
  @spec text(t()) :: String.t()
  def text(%__MODULE__{message: message}), do: Message.text(message)

  @doc "Extract tool calls from the response message."
  @spec tool_calls(t()) :: [map()]
  def tool_calls(%__MODULE__{message: %{content: content}}) do
    content
    |> Enum.filter(&(&1.kind == :tool_call))
    |> Enum.map(& &1.tool_call)
  end

  @doc "Concatenated reasoning/thinking text, or nil if none."
  @spec reasoning(t()) :: String.t() | nil
  def reasoning(%__MODULE__{message: %{content: content}}) do
    texts =
      content
      |> Enum.filter(&(&1.kind == :thinking))
      |> Enum.map(& &1.thinking.text)

    case texts do
      [] -> nil
      _ -> Enum.join(texts, "")
    end
  end
end
