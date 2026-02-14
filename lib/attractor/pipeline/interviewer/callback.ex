defmodule Attractor.Pipeline.Interviewer.Callback do
  @moduledoc """
  Callback-based interviewer. Delegates to a provided function.
  """
  @behaviour Attractor.Pipeline.Interviewer

  defstruct callback: nil

  @impl true
  def ask(_question) do
    # This is a placeholder; real usage goes through the struct
    %Attractor.Pipeline.Interviewer.Answer{value: :skipped}
  end

  @impl true
  def inform(_message, _stage), do: :ok

  @spec ask_with(function(), any()) :: any()
  def ask_with(callback, question) when is_function(callback, 1) do
    callback.(question)
  end
end
