defmodule Attractor.Pipeline.Transform.StylesheetApplication do
  @moduledoc """
  Applies the model_stylesheet to resolve llm_model, llm_provider, and
  reasoning_effort for each node.
  """
  @behaviour Attractor.Pipeline.Transform

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Stylesheet

  @impl true
  def apply(%Graph{} = graph) do
    Stylesheet.apply_stylesheet(graph)
  end
end
