defmodule Attractor.Pipeline.Stylesheet.Selector do
  @moduledoc """
  Stylesheet selectors with specificity ordering.
  """

  @type selector_type :: :universal | :class | :id

  @type t :: %__MODULE__{
          type: selector_type(),
          value: String.t(),
          specificity: non_neg_integer()
        }

  defstruct type: :universal, value: "*", specificity: 0

  @spec universal() :: t()
  def universal, do: %__MODULE__{type: :universal, value: "*", specificity: 0}

  @spec class(String.t()) :: t()
  def class(name), do: %__MODULE__{type: :class, value: name, specificity: 1}

  @spec id(String.t()) :: t()
  def id(name), do: %__MODULE__{type: :id, value: name, specificity: 2}

  @spec matches?(t(), String.t(), [String.t()]) :: boolean()
  def matches?(%__MODULE__{type: :universal}, _node_id, _classes), do: true
  def matches?(%__MODULE__{type: :id, value: id}, node_id, _classes), do: id == node_id
  def matches?(%__MODULE__{type: :class, value: cls}, _node_id, classes), do: cls in classes
end
