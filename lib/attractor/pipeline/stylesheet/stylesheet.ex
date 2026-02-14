defmodule Attractor.Pipeline.Stylesheet do
  @moduledoc """
  Applies parsed stylesheet rules to graph nodes by specificity.
  """

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.Node
  alias Attractor.Pipeline.Stylesheet.{Parser, Rule, Selector}

  @recognized_properties ~w(llm_model llm_provider reasoning_effort)

  @spec apply_stylesheet(Graph.t()) :: Graph.t()
  def apply_stylesheet(%Graph{} = graph) do
    stylesheet_source = Graph.model_stylesheet(graph)

    case Parser.parse(stylesheet_source) do
      {:ok, []} ->
        graph

      {:ok, rules} ->
        apply_rules(graph, rules)

      {:error, _} ->
        graph
    end
  end

  @spec apply_rules(Graph.t(), [Rule.t()]) :: Graph.t()
  def apply_rules(%Graph{} = graph, rules) do
    Graph.update_all_nodes(graph, fn node ->
      apply_rules_to_node(node, rules)
    end)
  end

  defp apply_rules_to_node(%Node{} = node, rules) do
    classes = Node.classes(node)

    # Remember which properties were explicitly set on the node (before stylesheet)
    explicit = explicit_properties(node)

    # Collect matching rules sorted by specificity (lowest first, so later overrides)
    matching =
      rules
      |> Enum.filter(fn %Rule{selector: sel} -> Selector.matches?(sel, node.id, classes) end)
      |> Enum.sort_by(fn %Rule{selector: %{specificity: s}} -> s end)

    # Apply declarations from lowest to highest specificity
    # Higher specificity overrides lower, but explicit node attrs always win
    Enum.reduce(matching, node, fn %Rule{declarations: decls}, acc ->
      Enum.reduce(decls, acc, fn {prop, value}, n ->
        apply_property(n, prop, value, explicit)
      end)
    end)
  end

  defp explicit_properties(%Node{} = node) do
    @recognized_properties
    |> Enum.filter(fn prop ->
      val = Map.get(node, String.to_existing_atom(prop))
      val != "" && !is_nil(val)
    end)
    |> MapSet.new()
  end

  defp apply_property(%Node{} = node, prop, value, explicit)
       when prop in @recognized_properties do
    # Never override explicit node attributes
    if MapSet.member?(explicit, prop) do
      node
    else
      Map.put(node, String.to_existing_atom(prop), value)
    end
  end

  defp apply_property(node, _prop, _value, _explicit), do: node
end
