defmodule Attractor.Pipeline.Validation.Rules.PromptOnLlmNodes do
  @behaviour Attractor.Pipeline.Validation.LintRule

  alias Attractor.Pipeline.Handler.Registry, as: HandlerRegistry
  alias Attractor.Pipeline.Validation.Diagnostic

  @impl true
  def name, do: "prompt_on_llm_nodes"

  @impl true
  def apply(graph) do
    registry = HandlerRegistry.new()

    Enum.flat_map(graph.nodes, fn {_id, node} ->
      handler = HandlerRegistry.resolve(registry, node)

      if handler == Attractor.Pipeline.Handler.CodergenHandler do
        if node.prompt == "" && node.label == node.id do
          [
            Diagnostic.warning(
              "prompt_on_llm_nodes",
              "LLM node '#{node.id}' has no prompt or descriptive label",
              node_id: node.id,
              fix: "Add a prompt attribute to the node"
            )
          ]
        else
          []
        end
      else
        []
      end
    end)
  end
end
