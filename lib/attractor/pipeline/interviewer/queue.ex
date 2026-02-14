defmodule Attractor.Pipeline.Interviewer.Queue do
  @moduledoc """
  Queue-based interviewer for deterministic testing.
  Reads answers from a pre-filled Agent-backed queue.
  """
  @behaviour Attractor.Pipeline.Interviewer

  alias Attractor.Pipeline.Interviewer.Answer

  defstruct agent: nil

  @spec new([Answer.t()]) :: module()
  def new(answers \\ []) do
    {:ok, agent} = Agent.start_link(fn -> :queue.from_list(answers) end)
    agent
  end

  @spec ask_from(pid(), any()) :: Answer.t()
  def ask_from(agent, _question) do
    Agent.get_and_update(agent, fn queue ->
      case :queue.out(queue) do
        {{:value, answer}, rest} -> {answer, rest}
        {:empty, queue} -> {%Answer{value: :skipped}, queue}
      end
    end)
  end

  # The behaviour expects a module with ask/1, so we use a wrapper approach.
  # Users should use the Callback interviewer with ask_from/2 instead.
  @impl true
  def ask(_question) do
    %Answer{value: :skipped}
  end

  @impl true
  def inform(_message, _stage), do: :ok
end
