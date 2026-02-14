defmodule Attractor.Pipeline.Handler do
  @moduledoc """
  Behaviour for pipeline node handlers.
  """

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.Node
  alias Attractor.Pipeline.State.{Context, Outcome}

  @callback execute(Node.t(), Context.t(), Graph.t(), String.t()) ::
              {Outcome.t(), Context.t()}
end
