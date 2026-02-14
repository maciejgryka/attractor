defmodule Attractor.Pipeline.Event.Manager do
  @moduledoc """
  Registry-based pub/sub for pipeline events.
  Uses the Attractor.Pipeline.EventRegistry (Registry with :duplicate keys).
  """

  @registry Attractor.Pipeline.EventRegistry

  @spec subscribe(String.t()) :: :ok
  def subscribe(pipeline_id) do
    Registry.register(@registry, pipeline_id, [])
    :ok
  end

  @spec unsubscribe(String.t()) :: :ok
  def unsubscribe(pipeline_id) do
    Registry.unregister(@registry, pipeline_id)
    :ok
  end

  @spec emit(String.t(), any()) :: :ok
  def emit(pipeline_id, event) do
    Registry.dispatch(@registry, pipeline_id, fn entries ->
      for {pid, _value} <- entries do
        send(pid, {:pipeline_event, pipeline_id, event})
      end
    end)

    :ok
  end
end
