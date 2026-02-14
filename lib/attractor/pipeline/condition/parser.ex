defmodule Attractor.Pipeline.Condition.Parser do
  @moduledoc """
  Parses condition expressions like "outcome=success && context.x=true"
  into clause structs for evaluation.
  """

  defmodule Clause do
    @moduledoc "A single condition clause: key op value"
    @type op :: :eq | :neq
    @type t :: %__MODULE__{key: String.t(), op: op(), value: String.t()}
    defstruct key: "", op: :eq, value: ""
  end

  @type parsed :: [Clause.t()]

  @spec parse(String.t()) :: {:ok, parsed()} | {:error, String.t()}
  def parse(""), do: {:ok, []}
  def parse(nil), do: {:ok, []}

  def parse(condition) when is_binary(condition) do
    clauses =
      condition
      |> String.split("&&")
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))
      |> Enum.map(&parse_clause/1)

    errors = for {:error, msg} <- clauses, do: msg

    if errors == [] do
      {:ok, for({:ok, c} <- clauses, do: c)}
    else
      {:error, "Invalid condition: #{Enum.join(errors, ", ")}"}
    end
  end

  @spec parse_clause(String.t()) :: {:ok, Clause.t()} | {:error, String.t()}
  defp parse_clause(clause) do
    cond do
      String.contains?(clause, "!=") ->
        case String.split(clause, "!=", parts: 2) do
          [key, value] ->
            {:ok, %Clause{key: String.trim(key), op: :neq, value: String.trim(value)}}

          _ ->
            {:error, "Invalid clause: #{clause}"}
        end

      String.contains?(clause, "=") ->
        case String.split(clause, "=", parts: 2) do
          [key, value] ->
            {:ok, %Clause{key: String.trim(key), op: :eq, value: String.trim(value)}}

          _ ->
            {:error, "Invalid clause: #{clause}"}
        end

      true ->
        # Bare key: check if truthy
        {:ok, %Clause{key: String.trim(clause), op: :eq, value: "true"}}
    end
  end
end
