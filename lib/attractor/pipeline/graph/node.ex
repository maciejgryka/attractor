defmodule Attractor.Pipeline.Graph.Node do
  @moduledoc """
  A node in the pipeline graph. Represents a single stage/task.
  """

  @type t :: %__MODULE__{
          id: String.t(),
          label: String.t(),
          shape: String.t(),
          type: String.t(),
          prompt: String.t(),
          max_retries: non_neg_integer(),
          goal_gate: boolean(),
          retry_target: String.t(),
          fallback_retry_target: String.t(),
          fidelity: String.t(),
          thread_id: String.t(),
          class: String.t(),
          timeout: non_neg_integer() | nil,
          llm_model: String.t(),
          llm_provider: String.t(),
          reasoning_effort: String.t(),
          auto_status: boolean(),
          allow_partial: boolean(),
          attrs: %{String.t() => any()}
        }

  @enforce_keys [:id]
  defstruct id: "",
            label: "",
            shape: "box",
            type: "",
            prompt: "",
            max_retries: 0,
            goal_gate: false,
            retry_target: "",
            fallback_retry_target: "",
            fidelity: "",
            thread_id: "",
            class: "",
            timeout: nil,
            llm_model: "",
            llm_provider: "",
            reasoning_effort: "high",
            auto_status: false,
            allow_partial: false,
            attrs: %{}

  @known_attrs ~w(label shape type prompt max_retries goal_gate retry_target
    fallback_retry_target fidelity thread_id class timeout llm_model
    llm_provider reasoning_effort auto_status allow_partial)

  @spec from_attrs(String.t(), map()) :: t()
  def from_attrs(id, attrs) when is_map(attrs) do
    %__MODULE__{
      id: id,
      label: Map.get(attrs, "label", id),
      shape: Map.get(attrs, "shape", "box"),
      type: Map.get(attrs, "type", ""),
      prompt: Map.get(attrs, "prompt", ""),
      max_retries: parse_int(Map.get(attrs, "max_retries", "0")),
      goal_gate: parse_bool(Map.get(attrs, "goal_gate", "false")),
      retry_target: Map.get(attrs, "retry_target", ""),
      fallback_retry_target: Map.get(attrs, "fallback_retry_target", ""),
      fidelity: Map.get(attrs, "fidelity", ""),
      thread_id: Map.get(attrs, "thread_id", ""),
      class: Map.get(attrs, "class", ""),
      timeout: parse_timeout(Map.get(attrs, "timeout")),
      llm_model: Map.get(attrs, "llm_model", ""),
      llm_provider: Map.get(attrs, "llm_provider", ""),
      reasoning_effort: Map.get(attrs, "reasoning_effort", "high"),
      auto_status: parse_bool(Map.get(attrs, "auto_status", "false")),
      allow_partial: parse_bool(Map.get(attrs, "allow_partial", "false")),
      attrs: Map.drop(attrs, @known_attrs)
    }
  end

  @spec classes(t()) :: [String.t()]
  def classes(%__MODULE__{class: ""}), do: []

  def classes(%__MODULE__{class: class}) do
    class |> String.split(",") |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
  end

  defp parse_int(val) when is_integer(val), do: val
  defp parse_int(val) when is_binary(val), do: String.to_integer(val)
  defp parse_int(_), do: 0

  defp parse_bool(true), do: true
  defp parse_bool("true"), do: true
  defp parse_bool(_), do: false

  defp parse_timeout(nil), do: nil
  defp parse_timeout(val) when is_integer(val), do: val

  defp parse_timeout(val) when is_binary(val) do
    case parse_duration(val) do
      {:ok, ms} -> ms
      _ -> nil
    end
  end

  defp parse_duration(str) do
    cond do
      String.ends_with?(str, "ms") ->
        {:ok, str |> String.trim_trailing("ms") |> String.to_integer()}

      String.ends_with?(str, "s") ->
        val = str |> String.trim_trailing("s") |> String.to_integer()
        {:ok, val * 1000}

      String.ends_with?(str, "m") ->
        val = str |> String.trim_trailing("m") |> String.to_integer()
        {:ok, val * 60_000}

      String.ends_with?(str, "h") ->
        val = str |> String.trim_trailing("h") |> String.to_integer()
        {:ok, val * 3_600_000}

      String.ends_with?(str, "d") ->
        val = str |> String.trim_trailing("d") |> String.to_integer()
        {:ok, val * 86_400_000}

      true ->
        :error
    end
  end
end
