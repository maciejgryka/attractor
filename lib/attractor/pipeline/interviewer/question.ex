defmodule Attractor.Pipeline.Interviewer.Question do
  @moduledoc """
  A question presented to a human via the Interviewer interface.
  """

  @type question_type :: :yes_no | :multiple_choice | :freeform | :confirmation

  @type t :: %__MODULE__{
          text: String.t(),
          type: question_type(),
          options: [Option.t()],
          default: any(),
          timeout_seconds: number() | nil,
          stage: String.t(),
          metadata: map()
        }

  defstruct text: "",
            type: :multiple_choice,
            options: [],
            default: nil,
            timeout_seconds: nil,
            stage: "",
            metadata: %{}

  defmodule Option do
    @moduledoc "A selectable option for multiple-choice questions."
    @type t :: %__MODULE__{key: String.t(), label: String.t()}
    defstruct key: "", label: ""
  end
end
