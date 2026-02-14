defmodule Attractor.LLM.Warning do
  @moduledoc """
  Non-fatal warning from a provider response.
  """

  @type t :: %__MODULE__{
          message: String.t(),
          code: String.t() | nil
        }

  @enforce_keys [:message]
  defstruct [:message, :code]
end
