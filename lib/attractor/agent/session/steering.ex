defmodule Attractor.Agent.Session.Steering do
  @moduledoc """
  Steering and follow-up queue management using Erlang :queue.

  Steering messages are injected between tool rounds.
  Follow-up messages are processed after the current input completes.
  """

  alias Attractor.Agent.EventEmitter
  alias Attractor.Agent.Turn.SteeringTurn

  @doc "Drain all steering messages from the queue into the history."
  @spec drain_steering(:queue.queue(String.t()), String.t()) ::
          {:queue.queue(String.t()), [SteeringTurn.t()]}
  def drain_steering(queue, session_id) do
    drain_steering(queue, session_id, [])
  end

  defp drain_steering(queue, session_id, acc) do
    case :queue.out(queue) do
      {{:value, msg}, rest} ->
        EventEmitter.emit(:steering_injected, session_id, %{content: msg})
        turn = SteeringTurn.new(msg)
        drain_steering(rest, session_id, acc ++ [turn])

      {:empty, queue} ->
        {queue, acc}
    end
  end

  @doc "Enqueue a steering message."
  @spec enqueue_steering(:queue.queue(String.t()), String.t()) :: :queue.queue(String.t())
  def enqueue_steering(queue, message) do
    :queue.in(message, queue)
  end

  @doc "Enqueue a follow-up message."
  @spec enqueue_followup(:queue.queue(String.t()), String.t()) :: :queue.queue(String.t())
  def enqueue_followup(queue, message) do
    :queue.in(message, queue)
  end

  @doc "Dequeue the next follow-up message."
  @spec dequeue_followup(:queue.queue(String.t())) ::
          {:ok, String.t(), :queue.queue(String.t())} | :empty
  def dequeue_followup(queue) do
    case :queue.out(queue) do
      {{:value, msg}, rest} -> {:ok, msg, rest}
      {:empty, _queue} -> :empty
    end
  end
end
