defmodule Attractor.Pipeline.Interviewer do
  @moduledoc "Behaviour for human-in-the-loop interaction."

  alias Attractor.Pipeline.Interviewer.{Answer, Question}

  @callback ask(Question.t()) :: Answer.t()
  @callback inform(String.t(), String.t()) :: :ok

  @optional_callbacks [inform: 2]
end
