defmodule Attractor.Pipeline.Engine.Runner do
  @moduledoc """
  GenServer that executes a pipeline. Uses handle_continue(:execute_step, state)
  per step to remain responsive to status/cancel messages.
  """

  use GenServer

  alias Attractor.Pipeline.Config
  alias Attractor.Pipeline.Engine.{EdgeSelector, GoalGate, Retry}
  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.Query
  alias Attractor.Pipeline.Handler.Registry, as: HandlerRegistry
  alias Attractor.Pipeline.State.{Context, Outcome}

  defmodule State do
    @type t :: %__MODULE__{
            graph: Graph.t(),
            config: Config.t(),
            context: Context.t(),
            handler_registry: HandlerRegistry.t(),
            current_node_id: String.t() | nil,
            completed_nodes: [String.t()],
            node_outcomes: %{String.t() => Outcome.t()},
            status: :idle | :running | :completed | :failed | :cancelled,
            final_outcome: Outcome.t() | nil,
            caller: pid() | nil
          }

    defstruct graph: nil,
              config: nil,
              context: nil,
              handler_registry: nil,
              current_node_id: nil,
              completed_nodes: [],
              node_outcomes: %{},
              status: :idle,
              final_outcome: nil,
              caller: nil
  end

  # Client API

  @spec start_link(Graph.t(), Config.t(), keyword()) :: GenServer.on_start()
  def start_link(graph, config, opts \\ []) do
    GenServer.start_link(__MODULE__, {graph, config, opts}, opts)
  end

  @spec run(Graph.t(), Config.t(), keyword()) :: {:ok, Outcome.t(), Context.t()} | {:error, any()}
  def run(graph, config, opts \\ []) do
    timeout = Keyword.get(opts, :timeout, :infinity)

    case start_link(graph, config) do
      {:ok, pid} ->
        ref = Process.monitor(pid)
        GenServer.cast(pid, {:start, self()})

        receive do
          {:pipeline_complete, outcome, context} ->
            Process.demonitor(ref, [:flush])
            {:ok, outcome, context}

          {:pipeline_error, error} ->
            Process.demonitor(ref, [:flush])
            {:error, error}

          {:DOWN, ^ref, :process, ^pid, reason} ->
            {:error, {:runner_crashed, reason}}
        after
          timeout ->
            GenServer.stop(pid, :normal)
            {:error, :timeout}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  @spec status(GenServer.server()) :: map()
  def status(server) do
    GenServer.call(server, :status)
  end

  @spec cancel(GenServer.server()) :: :ok
  def cancel(server) do
    GenServer.cast(server, :cancel)
  end

  # Server callbacks

  @impl true
  def init({graph, config, _opts}) do
    handler_registry =
      HandlerRegistry.new(overrides: Map.get(config, :handler_overrides, %{}))

    context =
      Context.new()
      |> mirror_graph_attributes(graph)
      |> Context.apply_updates(Map.get(config, :initial_context, %{}))

    # Set internal references
    context =
      if config.backend do
        Context.set(context, "internal.backend", config.backend)
      else
        context
      end

    context =
      if config.interviewer do
        Context.set(context, "internal.interviewer", config.interviewer)
      else
        context
      end

    state = %State{
      graph: graph,
      config: config,
      context: context,
      handler_registry: handler_registry,
      status: :idle
    }

    {:ok, state}
  end

  @impl true
  def handle_cast({:start, caller}, %State{status: :idle} = state) do
    case Query.find_start_node(state.graph) do
      {:ok, start_node} ->
        state = %{state | current_node_id: start_node.id, status: :running, caller: caller}
        {:noreply, state, {:continue, :execute_step}}

      {:error, msg} ->
        if caller, do: send(caller, {:pipeline_error, msg})
        {:stop, :normal, %{state | status: :failed}}
    end
  end

  @impl true
  def handle_cast(:cancel, state) do
    state = %{state | status: :cancelled}

    if state.caller do
      send(state.caller, {:pipeline_error, :cancelled})
    end

    {:stop, :normal, state}
  end

  @impl true
  def handle_call(:status, _from, state) do
    info = %{
      status: state.status,
      current_node: state.current_node_id,
      completed_nodes: state.completed_nodes,
      node_count: map_size(state.graph.nodes)
    }

    {:reply, info, state}
  end

  @impl true
  def handle_continue(:execute_step, %State{status: :cancelled} = state) do
    {:noreply, state}
  end

  @impl true
  def handle_continue(:execute_step, %State{} = state) do
    node = Graph.get_node(state.graph, state.current_node_id)

    # Step 1: Check for terminal node
    if Query.is_terminal?(node) do
      handle_terminal(node, state)
    else
      # Step 2: Execute node handler with retry policy
      retry_policy = Retry.build_retry_policy(node, state.graph)
      handler = HandlerRegistry.resolve(state.handler_registry, node)

      execute_fn = fn n, ctx, g, lr -> handler.execute(n, ctx, g, lr) end

      {outcome, new_context} =
        Retry.execute_with_retry(
          node,
          state.context,
          state.graph,
          state.config.logs_root,
          retry_policy,
          execute_fn
        )

      # Step 3: Record completion
      completed = state.completed_nodes ++ [node.id]
      node_outcomes = Map.put(state.node_outcomes, node.id, outcome)

      # Step 4: Apply context updates
      new_context = Context.apply_updates(new_context, outcome.context_updates)
      new_context = Context.set(new_context, "outcome", Atom.to_string(outcome.status))

      new_context =
        if outcome.preferred_label == "" do
          new_context
        else
          Context.set(new_context, "preferred_label", outcome.preferred_label)
        end

      # Step 5: Save checkpoint (write to logs_root if configured)
      save_checkpoint(state.config.logs_root, node.id, completed, new_context)

      # Step 6: Select next edge
      next_edge = EdgeSelector.select_edge(state.graph, node.id, outcome, new_context)

      state = %{
        state
        | context: new_context,
          completed_nodes: completed,
          node_outcomes: node_outcomes
      }

      cond do
        is_nil(next_edge) ->
          if outcome.status == :fail do
            finish(state, Outcome.fail("Stage failed with no outgoing fail edge"))
          else
            finish(state, outcome)
          end

        next_edge.loop_restart ->
          # Handle loop_restart: restart the pipeline
          finish(state, outcome)

        true ->
          # Step 8: Advance to next node
          state = %{state | current_node_id: next_edge.to}
          {:noreply, state, {:continue, :execute_step}}
      end
    end
  end

  defp handle_terminal(_node, state) do
    case GoalGate.check_goal_gates(state.graph, state.node_outcomes) do
      {:ok, _} ->
        last_outcome =
          case state.completed_nodes do
            [] -> Outcome.success()
            _ -> Map.get(state.node_outcomes, List.last(state.completed_nodes), Outcome.success())
          end

        finish(state, last_outcome)

      {:unsatisfied, failed_gate} ->
        retry_target = GoalGate.get_retry_target(failed_gate, state.graph)

        if retry_target do
          state = %{state | current_node_id: retry_target}
          {:noreply, state, {:continue, :execute_step}}
        else
          finish(state, Outcome.fail("Goal gate unsatisfied and no retry target"))
        end
    end
  end

  defp finish(state, outcome) do
    state = %{state | status: :completed, final_outcome: outcome}

    if state.caller do
      send(state.caller, {:pipeline_complete, outcome, state.context})
    end

    {:noreply, state}
  end

  defp mirror_graph_attributes(context, graph) do
    goal = Graph.goal(graph)

    context =
      if goal == "" do
        context
      else
        Context.set(context, "graph.goal", goal)
      end

    # Mirror other graph attrs with "graph." prefix
    Enum.reduce(graph.attrs, context, fn {key, value}, ctx ->
      Context.set(ctx, "graph.#{key}", value)
    end)
  end

  defp save_checkpoint("", _node_id, _completed, _context), do: :ok
  defp save_checkpoint(nil, _node_id, _completed, _context), do: :ok

  defp save_checkpoint(logs_root, node_id, completed, context) do
    checkpoint = %{
      "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601(),
      "current_node" => node_id,
      "completed_nodes" => completed,
      "context" => Context.snapshot(context)
    }

    File.mkdir_p(logs_root)
    File.write(Path.join(logs_root, "checkpoint.json"), Jason.encode!(checkpoint))
  end
end
