defmodule Attractor.Pipeline.Interviewer.Recording do
  @moduledoc """
  Wraps another interviewer and records all question-answer pairs.
  """

  alias Attractor.Pipeline.Interviewer.{Answer, Question}

  defstruct inner: nil, recordings_agent: nil

  @spec new(module()) :: %__MODULE__{}
  def new(inner_module) do
    {:ok, agent} = Agent.start_link(fn -> [] end)
    %__MODULE__{inner: inner_module, recordings_agent: agent}
  end

  @spec ask(%__MODULE__{}, Question.t()) :: Answer.t()
  def ask(%__MODULE__{inner: inner, recordings_agent: agent}, question) do
    answer = inner.ask(question)
    Agent.update(agent, fn recordings -> [{question, answer} | recordings] end)
    answer
  end

  @spec recordings(%__MODULE__{}) :: [{Question.t(), Answer.t()}]
  def recordings(%__MODULE__{recordings_agent: agent}) do
    Agent.get(agent, &Enum.reverse/1)
  end
end
