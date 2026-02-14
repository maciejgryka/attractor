defmodule Attractor.Agent.Session do
  @moduledoc """
  GenServer managing a single agent session.

  The agentic loop runs as chained handle_continue callbacks,
  keeping the session responsive to steer/abort casts between iterations.
  """

  use GenServer

  alias Attractor.Agent.Session.{State, Config, Steering, Loop}
  alias Attractor.Agent.Turn.UserTurn
  alias Attractor.Agent.EventEmitter

  # --- Public API ---

  @doc """
  Start a new session.

  Required options:
    - `:profile` - a provider profile struct implementing the Profile behaviour
    - `:exec_env` - an execution environment struct
    - `:complete_fn` - a function (Request.t() -> {:ok, Response.t()} | {:error, term()})

  Optional:
    - `:id` - session ID (auto-generated if not provided)
    - `:config` - SessionConfig (defaults used if not provided)
    - `:depth` - subagent nesting depth (default: 0)
    - `:name` - GenServer name (auto-generated via Registry if not provided)
  """
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    id = opts[:id] || generate_id()
    name = opts[:name] || via(id)
    GenServer.start_link(__MODULE__, Keyword.put(opts, :id, id), name: name)
  end

  @doc "Submit user input to the session."
  @spec submit(GenServer.server(), String.t()) :: :ok | {:error, term()}
  def submit(session, input) do
    GenServer.call(session, {:submit, input}, :infinity)
  end

  @doc "Inject a steering message between tool rounds."
  @spec steer(GenServer.server(), String.t()) :: :ok
  def steer(session, message) do
    GenServer.cast(session, {:steer, message})
  end

  @doc "Queue a follow-up message to process after current input completes."
  @spec follow_up(GenServer.server(), String.t()) :: :ok
  def follow_up(session, message) do
    GenServer.cast(session, {:follow_up, message})
  end

  @doc "Signal the session to abort."
  @spec abort(GenServer.server()) :: :ok
  def abort(session) do
    GenServer.cast(session, :abort)
  end

  @doc "Close the session."
  @spec close(GenServer.server()) :: :ok
  def close(session) do
    GenServer.cast(session, :close)
  end

  @doc "Get the current session state."
  @spec get_state(GenServer.server()) :: State.t()
  def get_state(session) do
    GenServer.call(session, :get_state)
  end

  @doc "Get the session history."
  @spec get_history(GenServer.server()) :: [Attractor.Agent.Turn.t()]
  def get_history(session) do
    GenServer.call(session, :get_history)
  end

  # --- GenServer Callbacks ---

  @impl true
  def init(opts) do
    id = opts[:id]
    config = opts[:config] || Config.new()
    profile = opts[:profile] || raise ArgumentError, "profile is required"
    exec_env = opts[:exec_env] || raise ArgumentError, "exec_env is required"
    complete_fn = opts[:complete_fn] || raise ArgumentError, "complete_fn is required"
    depth = opts[:depth] || 0

    state = %State{
      id: id,
      state: :idle,
      config: config,
      history: [],
      steering_queue: :queue.new(),
      followup_queue: :queue.new(),
      subagents: %{},
      round_count: 0,
      abort_signaled: false,
      depth: depth
    }

    EventEmitter.emit(:session_start, id, %{})

    {:ok, {state, profile, exec_env, complete_fn}}
  end

  @impl true
  def handle_call(
        {:submit, input},
        _from,
        {%State{state: session_state} = state, profile, exec_env, complete_fn}
      )
      when session_state in [:idle, :awaiting_input] do
    # Append user turn
    user_turn = UserTurn.new(input)
    state = %{state | state: :processing, history: state.history ++ [user_turn], round_count: 0}
    EventEmitter.emit(:user_input, state.id, %{content: input})

    # Drain any pending steering messages
    {new_queue, steering_turns} = Steering.drain_steering(state.steering_queue, state.id)
    state = %{state | steering_queue: new_queue, history: state.history ++ steering_turns}

    {:reply, :ok, {state, profile, exec_env, complete_fn}, {:continue, :loop_iteration}}
  end

  def handle_call({:submit, _input}, _from, {state, profile, exec_env, complete_fn}) do
    {:reply, {:error, {:invalid_state, state.state}}, {state, profile, exec_env, complete_fn}}
  end

  def handle_call(:get_state, _from, {state, profile, exec_env, complete_fn}) do
    {:reply, state, {state, profile, exec_env, complete_fn}}
  end

  def handle_call(:get_history, _from, {state, profile, exec_env, complete_fn}) do
    {:reply, state.history, {state, profile, exec_env, complete_fn}}
  end

  @impl true
  def handle_cast({:steer, message}, {state, profile, exec_env, complete_fn}) do
    new_queue = Steering.enqueue_steering(state.steering_queue, message)
    {:noreply, {%{state | steering_queue: new_queue}, profile, exec_env, complete_fn}}
  end

  def handle_cast({:follow_up, message}, {state, profile, exec_env, complete_fn}) do
    new_queue = Steering.enqueue_followup(state.followup_queue, message)
    {:noreply, {%{state | followup_queue: new_queue}, profile, exec_env, complete_fn}}
  end

  def handle_cast(:abort, {state, profile, exec_env, complete_fn}) do
    EventEmitter.emit(:session_end, state.id, %{reason: :aborted})
    {:noreply, {%{state | abort_signaled: true, state: :closed}, profile, exec_env, complete_fn}}
  end

  def handle_cast(:close, {state, profile, exec_env, complete_fn}) do
    EventEmitter.emit(:session_end, state.id, %{reason: :closed})
    {:noreply, {%{state | state: :closed}, profile, exec_env, complete_fn}}
  end

  @impl true
  def handle_continue(:loop_iteration, {state, profile, exec_env, complete_fn}) do
    case Loop.iterate(state, profile, exec_env, complete_fn) do
      {:continue, new_state} ->
        {:noreply, {new_state, profile, exec_env, complete_fn}, {:continue, :loop_iteration}}

      {:done, new_state} ->
        # Check for follow-up messages
        case Steering.dequeue_followup(new_state.followup_queue) do
          {:ok, next_input, rest_queue} ->
            user_turn = UserTurn.new(next_input)

            new_state = %{
              new_state
              | state: :processing,
                followup_queue: rest_queue,
                history: new_state.history ++ [user_turn],
                round_count: 0
            }

            EventEmitter.emit(:user_input, new_state.id, %{content: next_input})
            {:noreply, {new_state, profile, exec_env, complete_fn}, {:continue, :loop_iteration}}

          :empty ->
            EventEmitter.emit(:session_end, new_state.id, %{})
            {:noreply, {new_state, profile, exec_env, complete_fn}}
        end

      {:error, new_state, _reason} ->
        EventEmitter.emit(:session_end, new_state.id, %{reason: :error})
        {:noreply, {new_state, profile, exec_env, complete_fn}}
    end
  end

  # --- Helpers ---

  defp generate_id do
    :crypto.strong_rand_bytes(16)
    |> Base.hex_encode32(case: :lower, padding: false)
    |> binary_part(0, 20)
  end

  defp via(id) do
    {:via, Registry, {Attractor.Agent.SessionRegistry, id}}
  end
end
