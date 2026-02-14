defmodule Attractor.Agent.Session.SteeringTest do
  use ExUnit.Case, async: true

  alias Attractor.Agent.Session.Steering

  # We need PubSub running for EventEmitter
  setup do
    # The PubSub is started by the Application supervisor
    :ok
  end

  test "enqueue_steering/2 and drain_steering/2" do
    queue = :queue.new()
    queue = Steering.enqueue_steering(queue, "msg1")
    queue = Steering.enqueue_steering(queue, "msg2")

    {new_queue, turns} = Steering.drain_steering(queue, "test-session")
    assert length(turns) == 2
    assert Enum.at(turns, 0).content == "msg1"
    assert Enum.at(turns, 1).content == "msg2"
    assert :queue.is_empty(new_queue)
  end

  test "drain_steering/2 on empty queue returns no turns" do
    queue = :queue.new()
    {new_queue, turns} = Steering.drain_steering(queue, "test-session")
    assert turns == []
    assert :queue.is_empty(new_queue)
  end

  test "enqueue_followup/2 and dequeue_followup/1" do
    queue = :queue.new()
    queue = Steering.enqueue_followup(queue, "followup1")
    queue = Steering.enqueue_followup(queue, "followup2")

    {:ok, msg1, queue} = Steering.dequeue_followup(queue)
    assert msg1 == "followup1"

    {:ok, msg2, queue} = Steering.dequeue_followup(queue)
    assert msg2 == "followup2"

    assert :empty = Steering.dequeue_followup(queue)
  end
end
