defmodule Attractor.Pipeline.Handler.HumanHandler do
  @moduledoc """
  Wait-for-human handler (hexagon shape). Blocks until a human selects
  an option derived from the node's outgoing edges.
  """
  @behaviour Attractor.Pipeline.Handler

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Interviewer.{Answer, Question}
  alias Attractor.Pipeline.State.{Context, Outcome}

  @impl true
  def execute(node, context, graph, _logs_root) do
    interviewer = Context.get(context, "internal.interviewer")

    edges = Graph.outgoing_edges(graph, node.id)

    if edges == [] do
      {Outcome.fail("No outgoing edges for human gate"), context}
    else
      choices =
        Enum.map(edges, fn edge ->
          label = if edge.label == "", do: edge.to, else: edge.label
          key = parse_accelerator_key(label)
          %{key: key, label: label, to: edge.to}
        end)

      options =
        Enum.map(choices, fn c ->
          %Question.Option{key: c.key, label: c.label}
        end)

      question = %Question{
        text: if(node.label == "", do: "Select an option:", else: node.label),
        type: :multiple_choice,
        options: options,
        stage: node.id,
        timeout_seconds: node.timeout && node.timeout / 1000
      }

      answer =
        if interviewer do
          interviewer.ask(question)
        else
          # Default to first option
          %Answer{value: hd(options).key, selected_option: hd(options)}
        end

      case answer.value do
        :timeout ->
          default_choice = Map.get(node.attrs, "human.default_choice")

          if default_choice do
            selected = Enum.find(choices, hd(choices), &(&1.to == default_choice))

            {Outcome.success(
               suggested_next_ids: [selected.to],
               context_updates: %{
                 "human.gate.selected" => selected.key,
                 "human.gate.label" => selected.label
               }
             ), context}
          else
            {Outcome.new(:retry, failure_reason: "human gate timeout, no default"), context}
          end

        :skipped ->
          {Outcome.fail("human skipped interaction"), context}

        _ ->
          selected =
            Enum.find(choices, hd(choices), fn c ->
              c.key == to_string(answer.value) ||
                normalize_label(c.label) == normalize_label(to_string(answer.value))
            end)

          {Outcome.success(
             suggested_next_ids: [selected.to],
             context_updates: %{
               "human.gate.selected" => selected.key,
               "human.gate.label" => selected.label
             }
           ), context}
      end
    end
  end

  @spec parse_accelerator_key(String.t()) :: String.t()
  def parse_accelerator_key(label) do
    cond do
      # [K] Label
      Regex.match?(~r/^\[(\w)\]\s/, label) ->
        [_, key] = Regex.run(~r/^\[(\w)\]\s/, label)
        key

      # K) Label
      Regex.match?(~r/^(\w)\)\s/, label) ->
        [_, key] = Regex.run(~r/^(\w)\)\s/, label)
        key

      # K - Label
      Regex.match?(~r/^(\w)\s-\s/, label) ->
        [_, key] = Regex.run(~r/^(\w)\s-\s/, label)
        key

      # First character
      String.length(label) > 0 ->
        String.first(label)

      true ->
        ""
    end
  end

  defp normalize_label(label) do
    label
    |> String.downcase()
    |> String.trim()
    |> String.replace(~r/^\[(\w)\]\s*/, "")
    |> String.replace(~r/^(\w)\)\s*/, "")
    |> String.replace(~r/^(\w)\s-\s*/, "")
  end
end
