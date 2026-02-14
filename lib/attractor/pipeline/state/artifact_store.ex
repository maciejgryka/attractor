defmodule Attractor.Pipeline.State.ArtifactStore do
  @moduledoc """
  Named, typed storage for large stage outputs. File-backs artifacts above 100KB.
  """

  @file_backing_threshold 100_000

  defmodule ArtifactInfo do
    @type t :: %__MODULE__{
            id: String.t(),
            name: String.t(),
            size_bytes: non_neg_integer(),
            stored_at: String.t(),
            is_file_backed: boolean()
          }

    defstruct id: "", name: "", size_bytes: 0, stored_at: "", is_file_backed: false
  end

  @type t :: %__MODULE__{
          artifacts: %{String.t() => {ArtifactInfo.t(), any()}},
          base_dir: String.t() | nil
        }

  defstruct artifacts: %{}, base_dir: nil

  @spec new(keyword()) :: t()
  def new(opts \\ []) do
    %__MODULE__{base_dir: Keyword.get(opts, :base_dir)}
  end

  @spec store(t(), String.t(), String.t(), any()) :: {ArtifactInfo.t(), t()}
  def store(%__MODULE__{} = store, artifact_id, name, data) do
    size = byte_size(to_string(data))
    is_file_backed = size > @file_backing_threshold && store.base_dir != nil

    stored_data =
      if is_file_backed do
        dir = Path.join(store.base_dir, "artifacts")
        File.mkdir_p(dir)
        path = Path.join(dir, "#{artifact_id}.json")
        File.write!(path, Jason.encode!(data))
        path
      else
        data
      end

    info = %ArtifactInfo{
      id: artifact_id,
      name: name,
      size_bytes: size,
      stored_at: DateTime.utc_now() |> DateTime.to_iso8601(),
      is_file_backed: is_file_backed
    }

    artifacts = Map.put(store.artifacts, artifact_id, {info, stored_data})
    {info, %{store | artifacts: artifacts}}
  end

  @spec retrieve(t(), String.t()) :: {:ok, any()} | {:error, String.t()}
  def retrieve(%__MODULE__{artifacts: artifacts}, artifact_id) do
    case Map.get(artifacts, artifact_id) do
      nil ->
        {:error, "Artifact not found: #{artifact_id}"}

      {%ArtifactInfo{is_file_backed: true}, path} ->
        case File.read(path) do
          {:ok, content} -> Jason.decode(content)
          {:error, _} = err -> err
        end

      {_info, data} ->
        {:ok, data}
    end
  end

  @spec has?(t(), String.t()) :: boolean()
  def has?(%__MODULE__{artifacts: artifacts}, artifact_id) do
    Map.has_key?(artifacts, artifact_id)
  end

  @spec list(t()) :: [ArtifactInfo.t()]
  def list(%__MODULE__{artifacts: artifacts}) do
    Enum.map(artifacts, fn {_id, {info, _data}} -> info end)
  end

  @spec remove(t(), String.t()) :: t()
  def remove(%__MODULE__{} = store, artifact_id) do
    %{store | artifacts: Map.delete(store.artifacts, artifact_id)}
  end

  @spec clear(t()) :: t()
  def clear(%__MODULE__{} = store) do
    %{store | artifacts: %{}}
  end
end
