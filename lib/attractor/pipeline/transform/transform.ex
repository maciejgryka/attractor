defmodule Attractor.Pipeline.Transform do
  @moduledoc "Behaviour for pipeline graph transforms."

  alias Attractor.Pipeline.Graph

  @callback apply(Graph.t()) :: Graph.t()
end
