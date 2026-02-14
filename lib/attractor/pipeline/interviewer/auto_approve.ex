defmodule Attractor.Pipeline.Interviewer.AutoApprove do
  @moduledoc "Always selects YES or the first option. Used for testing and CI/CD."
  @behaviour Attractor.Pipeline.Interviewer

  alias Attractor.Pipeline.Interviewer.Answer

  @impl true
  def ask(question) do
    case question.type do
      type when type in [:yes_no, :confirmation] ->
        %Answer{value: :yes}

      :multiple_choice when question.options != [] ->
        first = hd(question.options)
        %Answer{value: first.key, selected_option: first}

      _ ->
        %Answer{value: "auto-approved", text: "auto-approved"}
    end
  end

  @impl true
  def inform(_message, _stage), do: :ok
end
