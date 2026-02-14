defmodule Attractor.Agent.EventEmitter do
  @moduledoc """
  Phoenix.PubSub bridge for agent session events.

  Events are published to topic "agent:session:<session_id>".
  """

  alias Attractor.Agent.Event

  @pubsub Attractor.PubSub

  @doc "Emit an event to subscribers."
  @spec emit(Event.event_kind(), String.t(), map()) :: :ok
  def emit(kind, session_id, data \\ %{}) do
    event = Event.new(kind, session_id, data)
    Phoenix.PubSub.broadcast(@pubsub, topic(session_id), {:agent_event, event})
    :ok
  end

  @doc "Subscribe to events for a session."
  @spec subscribe(String.t()) :: :ok | {:error, term()}
  def subscribe(session_id) do
    Phoenix.PubSub.subscribe(@pubsub, topic(session_id))
  end

  @doc "Unsubscribe from events for a session."
  @spec unsubscribe(String.t()) :: :ok
  def unsubscribe(session_id) do
    Phoenix.PubSub.unsubscribe(@pubsub, topic(session_id))
  end

  @doc "Returns the PubSub topic for a session."
  @spec topic(String.t()) :: String.t()
  def topic(session_id), do: "agent:session:#{session_id}"
end
