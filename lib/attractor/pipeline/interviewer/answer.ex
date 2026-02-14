defmodule Attractor.Pipeline.Interviewer.Answer do
  @moduledoc """
  An answer from a human to an Interviewer question.
  """

  alias Attractor.Pipeline.Interviewer.Question.Option

  @type answer_value :: :yes | :no | :skipped | :timeout | String.t()

  @type t :: %__MODULE__{
          value: answer_value(),
          selected_option: Option.t() | nil,
          text: String.t()
        }

  defstruct value: nil,
            selected_option: nil,
            text: ""
end
