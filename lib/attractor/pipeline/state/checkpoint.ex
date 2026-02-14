defmodule Attractor.Pipeline.State.Checkpoint do
  @moduledoc """
  Serializable checkpoint for crash recovery and resume.
  """

  @type t :: %__MODULE__{
          timestamp: String.t(),
          current_node: String.t(),
          completed_nodes: [String.t()],
          node_retries: %{String.t() => non_neg_integer()},
          context_values: map(),
          logs: [String.t()]
        }

  defstruct timestamp: "",
            current_node: "",
            completed_nodes: [],
            node_retries: %{},
            context_values: %{},
            logs: []

  @spec save(t(), String.t()) :: :ok | {:error, any()}
  def save(%__MODULE__{} = checkpoint, path) do
    data = %{
      "timestamp" => checkpoint.timestamp,
      "current_node" => checkpoint.current_node,
      "completed_nodes" => checkpoint.completed_nodes,
      "node_retries" => checkpoint.node_retries,
      "context" => serialize_context(checkpoint.context_values),
      "logs" => checkpoint.logs
    }

    dir = Path.dirname(path)
    File.mkdir_p(dir)

    case Jason.encode(data, pretty: true) do
      {:ok, json} -> File.write(path, json)
      {:error, _} = err -> err
    end
  end

  @spec load(String.t()) :: {:ok, t()} | {:error, any()}
  def load(path) do
    with {:ok, content} <- File.read(path),
         {:ok, data} <- Jason.decode(content) do
      checkpoint = %__MODULE__{
        timestamp: Map.get(data, "timestamp", ""),
        current_node: Map.get(data, "current_node", ""),
        completed_nodes: Map.get(data, "completed_nodes", []),
        node_retries: Map.get(data, "node_retries", %{}),
        context_values: Map.get(data, "context", %{}),
        logs: Map.get(data, "logs", [])
      }

      {:ok, checkpoint}
    end
  end

  @spec create(String.t(), [String.t()], map()) :: t()
  def create(current_node, completed_nodes, context_values) do
    %__MODULE__{
      timestamp: DateTime.utc_now() |> DateTime.to_iso8601(),
      current_node: current_node,
      completed_nodes: completed_nodes,
      context_values: serialize_context(context_values)
    }
  end

  defp serialize_context(values) when is_map(values) do
    Map.new(values, fn {k, v} -> {to_string(k), serialize_value(v)} end)
  end

  defp serialize_value(v) when is_binary(v), do: v
  defp serialize_value(v) when is_number(v), do: v
  defp serialize_value(v) when is_boolean(v), do: v
  defp serialize_value(v) when is_atom(v), do: Atom.to_string(v)
  defp serialize_value(v) when is_list(v), do: Enum.map(v, &serialize_value/1)
  defp serialize_value(v) when is_map(v), do: serialize_context(v)
  defp serialize_value(v), do: inspect(v)
end
