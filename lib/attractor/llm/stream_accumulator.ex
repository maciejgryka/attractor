defmodule Attractor.LLM.StreamAccumulator do
  @moduledoc """
  Collects StreamEvents into a complete Response.
  """

  alias Attractor.LLM.{
    ContentPart,
    FinishReason,
    Message,
    Response,
    StreamEvent,
    Usage
  }

  @type t :: %__MODULE__{
          id: String.t() | nil,
          model: String.t() | nil,
          provider: String.t() | nil,
          text_parts: %{String.t() => String.t()},
          reasoning_text: String.t(),
          tool_calls: %{String.t() => map()},
          finish_reason: FinishReason.t() | nil,
          usage: Usage.t() | nil,
          warnings: [map()],
          raw: map() | nil
        }

  defstruct id: nil,
            model: nil,
            provider: nil,
            text_parts: %{},
            reasoning_text: "",
            tool_calls: %{},
            finish_reason: nil,
            usage: nil,
            warnings: [],
            raw: nil

  @doc "Process a stream event and return the updated accumulator."
  @spec process(t(), StreamEvent.t()) :: t()
  def process(%__MODULE__{} = acc, %StreamEvent{} = event) do
    case event.type do
      :stream_start ->
        acc

      :text_start ->
        text_id = event.text_id || "default"
        %{acc | text_parts: Map.put_new(acc.text_parts, text_id, "")}

      :text_delta ->
        text_id = event.text_id || "default"

        text_parts =
          Map.update(acc.text_parts, text_id, event.delta || "", &(&1 <> (event.delta || "")))

        %{acc | text_parts: text_parts}

      :text_end ->
        acc

      :reasoning_start ->
        acc

      :reasoning_delta ->
        %{acc | reasoning_text: acc.reasoning_text <> (event.reasoning_delta || "")}

      :reasoning_end ->
        acc

      :tool_call_start ->
        tc = event.tool_call || %{}
        id = tc[:id] || tc["id"] || "unknown"
        %{acc | tool_calls: Map.put(acc.tool_calls, id, tc)}

      :tool_call_delta ->
        tc = event.tool_call || %{}
        id = tc[:id] || tc["id"] || "unknown"

        tool_calls =
          Map.update(acc.tool_calls, id, tc, fn existing ->
            raw =
              Map.get(existing, :raw_arguments, "") <>
                (tc[:raw_arguments] || tc["raw_arguments"] || "")

            Map.put(existing, :raw_arguments, raw)
          end)

        %{acc | tool_calls: tool_calls}

      :tool_call_end ->
        tc = event.tool_call || %{}
        id = tc[:id] || tc["id"] || "unknown"
        %{acc | tool_calls: Map.put(acc.tool_calls, id, tc)}

      :finish ->
        %{acc | finish_reason: event.finish_reason, usage: event.usage}

      _ ->
        acc
    end
  end

  @doc "Build the accumulated Response."
  @spec response(t()) :: Response.t()
  def response(%__MODULE__{} = acc) do
    content_parts = build_content_parts(acc)

    message = %Message{
      role: :assistant,
      content: content_parts
    }

    %Response{
      id: acc.id || "",
      model: acc.model || "",
      provider: acc.provider || "",
      message: message,
      finish_reason: acc.finish_reason || FinishReason.new(:stop),
      usage: acc.usage || %Usage{},
      raw: acc.raw,
      warnings: acc.warnings
    }
  end

  defp build_content_parts(acc) do
    thinking_parts =
      if acc.reasoning_text == "" do
        []
      else
        [ContentPart.thinking(acc.reasoning_text)]
      end

    text_parts =
      acc.text_parts
      |> Map.values()
      |> Enum.reject(&(&1 == ""))
      |> Enum.map(&ContentPart.text/1)

    tool_call_parts =
      acc.tool_calls
      |> Map.values()
      |> Enum.map(fn tc ->
        id = tc[:id] || tc["id"] || "unknown"
        name = tc[:name] || tc["name"] || ""
        args = tc[:arguments] || tc["arguments"] || %{}
        ContentPart.tool_call(id, name, args)
      end)

    thinking_parts ++ text_parts ++ tool_call_parts
  end
end
