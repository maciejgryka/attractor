defmodule Attractor.Pipeline.Interviewer.Console do
  @moduledoc "CLI interviewer. Reads from standard input with optional timeout."
  @behaviour Attractor.Pipeline.Interviewer

  alias Attractor.Pipeline.Interviewer.Answer

  @impl true
  def ask(question) do
    IO.puts("\n[?] #{question.text}")

    case question.type do
      :multiple_choice ->
        for opt <- question.options do
          IO.puts("  [#{opt.key}] #{opt.label}")
        end

        response = read_with_timeout("Select: ", question.timeout_seconds)
        find_matching_option(response, question)

      :yes_no ->
        response = read_with_timeout("[Y/N]: ", question.timeout_seconds)

        value =
          if String.downcase(String.trim(response || "")) in ["y", "yes"], do: :yes, else: :no

        %Answer{value: value}

      :confirmation ->
        response = read_with_timeout("[Y/N]: ", question.timeout_seconds)

        value =
          if String.downcase(String.trim(response || "")) in ["y", "yes"], do: :yes, else: :no

        %Answer{value: value}

      :freeform ->
        response = read_with_timeout("> ", question.timeout_seconds)
        %Answer{value: response || "", text: response || ""}
    end
  end

  @impl true
  def inform(message, stage) do
    IO.puts("[#{stage}] #{message}")
    :ok
  end

  defp read_with_timeout(prompt, nil) do
    IO.gets(prompt) |> to_string() |> String.trim()
  end

  defp read_with_timeout(prompt, timeout_seconds) do
    task = Task.async(fn -> IO.gets(prompt) |> to_string() |> String.trim() end)

    case Task.yield(task, round(timeout_seconds * 1000)) do
      {:ok, result} ->
        result

      nil ->
        Task.shutdown(task, :brutal_kill)
        nil
    end
  end

  defp find_matching_option(nil, _question), do: %Answer{value: :timeout}

  defp find_matching_option(response, question) do
    response = String.trim(response)

    found =
      Enum.find(question.options, fn opt ->
        String.downcase(opt.key) == String.downcase(response) ||
          String.downcase(opt.label) == String.downcase(response)
      end)

    if found do
      %Answer{value: found.key, selected_option: found}
    else
      # Fallback to first option
      first = List.first(question.options)

      if first,
        do: %Answer{value: first.key, selected_option: first},
        else: %Answer{value: response}
    end
  end
end
