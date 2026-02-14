defmodule Attractor.Pipeline.Validation.LintRule do
  @moduledoc "Behaviour for pipeline validation lint rules."

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Validation.Diagnostic

  @callback name() :: String.t()
  @callback apply(Graph.t()) :: [Diagnostic.t()]
end
