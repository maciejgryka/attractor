defmodule Attractor.Agent.Session.History do
  @moduledoc """
  Converts between Agent Turn types and LLM Message types.

  Turns are the agent's internal conversation representation.
  Messages are what the LLM SDK expects.
  """

  alias Attractor.Agent.Turn.{
    UserTurn,
    AssistantTurn,
    ToolResultsTurn,
    SystemTurn,
    SteeringTurn
  }

  alias Attractor.LLM.{Message, ContentPart}

  @doc "Convert a list of turns to a list of LLM messages."
  @spec turns_to_messages([Attractor.Agent.Turn.t()]) :: [Message.t()]
  def turns_to_messages(turns) do
    turns
    |> Enum.map(&turn_to_message/1)
    |> List.flatten()
  end

  @doc "Convert a single turn to one or more LLM messages."
  @spec turn_to_message(Attractor.Agent.Turn.t()) :: Message.t() | [Message.t()]
  def turn_to_message(%UserTurn{content: content}) do
    Message.user(content)
  end

  def turn_to_message(%AssistantTurn{} = turn) do
    content_parts = []

    # Add thinking/reasoning if present
    content_parts =
      if turn.reasoning do
        content_parts ++ [ContentPart.thinking(turn.reasoning)]
      else
        content_parts
      end

    # Add text content if present
    content_parts =
      if turn.content && turn.content != "" do
        content_parts ++ [ContentPart.text(turn.content)]
      else
        content_parts
      end

    # Add tool calls if present
    tool_call_parts =
      Enum.map(turn.tool_calls, fn tc ->
        id = tc[:id] || tc["id"]
        name = tc[:name] || tc["name"]
        args = tc[:arguments] || tc["arguments"] || %{}
        ContentPart.tool_call(id, name, args)
      end)

    content_parts = content_parts ++ tool_call_parts

    # If no content at all, add empty text
    content_parts = if content_parts == [], do: [ContentPart.text("")], else: content_parts

    %Message{role: :assistant, content: content_parts}
  end

  def turn_to_message(%ToolResultsTurn{results: results}) do
    Enum.map(results, fn result ->
      tool_call_id = result[:tool_call_id] || result["tool_call_id"]
      content = result[:content] || result["content"] || ""
      is_error = result[:is_error] || result["is_error"] || false
      Message.tool_result(tool_call_id, content, is_error)
    end)
  end

  def turn_to_message(%SystemTurn{content: content}) do
    Message.user("[System] #{content}")
  end

  def turn_to_message(%SteeringTurn{content: content}) do
    Message.user(content)
  end

  @doc "Count total turns in history (for turn limit checking)."
  @spec count_turns([Attractor.Agent.Turn.t()]) :: non_neg_integer()
  def count_turns(history) do
    length(history)
  end

  @doc "Estimate total characters in history (for context window awareness)."
  @spec estimate_chars([Attractor.Agent.Turn.t()]) :: non_neg_integer()
  def estimate_chars(history) do
    Enum.reduce(history, 0, fn turn, acc ->
      acc + turn_char_count(turn)
    end)
  end

  defp turn_char_count(%UserTurn{content: c}), do: String.length(c)

  defp turn_char_count(%AssistantTurn{content: c, reasoning: r}),
    do: String.length(c || "") + String.length(r || "")

  defp turn_char_count(%ToolResultsTurn{results: results}),
    do:
      Enum.reduce(results, 0, fn r, acc ->
        acc + String.length(to_string(r[:content] || r["content"] || ""))
      end)

  defp turn_char_count(%SystemTurn{content: c}), do: String.length(c)
  defp turn_char_count(%SteeringTurn{content: c}), do: String.length(c)
end
