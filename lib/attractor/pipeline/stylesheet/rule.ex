defmodule Attractor.Pipeline.Stylesheet.Rule do
  @moduledoc """
  A stylesheet rule: selector + declarations.
  """

  alias Attractor.Pipeline.Stylesheet.Selector

  @type t :: %__MODULE__{
          selector: Selector.t(),
          declarations: %{String.t() => String.t()}
        }

  defstruct selector: %Selector{}, declarations: %{}
end
