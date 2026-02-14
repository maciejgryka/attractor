defmodule Attractor.Pipeline.Handler.ParallelHandler do
  @moduledoc """
  Fan-out handler (component shape). Executes multiple branches concurrently
  using Task.async_stream under Task.Supervisor with bounded concurrency.
  """
  @behaviour Attractor.Pipeline.Handler

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.State.{Context, Outcome}

  @impl true
  def execute(node, context, graph, logs_root) do
    branches = Graph.outgoing_edges(graph, node.id)

    if branches == [] do
      {Outcome.fail("No branches for parallel node"), context}
    else
      join_policy = Map.get(node.attrs, "join_policy", "wait_all")
      max_parallel = parse_int(Map.get(node.attrs, "max_parallel", "4"))

      # Execute branches concurrently
      results =
        branches
        |> Task.async_stream(
          fn edge ->
            branch_context = Context.clone(context)
            execute_branch(edge.to, branch_context, graph, logs_root)
          end,
          max_concurrency: max_parallel,
          timeout: :infinity
        )
        |> Enum.map(fn
          {:ok, result} -> result
          {:exit, reason} -> Outcome.fail("Branch crashed: #{inspect(reason)}")
        end)

      # Store results in context
      serialized = Enum.map(results, &serialize_outcome/1)

      context_updates = %{
        "parallel.results" => Jason.encode!(serialized),
        "parallel.branch_count" => length(results),
        "parallel.success_count" => Enum.count(results, &Outcome.success?/1),
        "parallel.fail_count" => Enum.count(results, &(not Outcome.success?(&1)))
      }

      # Evaluate join policy
      success_count = Enum.count(results, &Outcome.success?/1)
      fail_count = length(results) - success_count

      outcome =
        case join_policy do
          "wait_all" ->
            if fail_count == 0 do
              Outcome.success(context_updates: context_updates)
            else
              Outcome.new(:partial_success, context_updates: context_updates)
            end

          "first_success" ->
            if success_count > 0 do
              Outcome.success(context_updates: context_updates)
            else
              Outcome.fail("All branches failed", context_updates: context_updates)
            end

          _ ->
            Outcome.success(context_updates: context_updates)
        end

      {outcome, context}
    end
  end

  defp execute_branch(node_id, context, graph, logs_root) do
    handler_registry = Attractor.Pipeline.Handler.Registry.new()
    node = Graph.get_node(graph, node_id)

    if node do
      handler = Attractor.Pipeline.Handler.Registry.resolve(handler_registry, node)
      {outcome, _ctx} = handler.execute(node, context, graph, logs_root)
      outcome
    else
      Outcome.fail("Branch node not found: #{node_id}")
    end
  end

  defp serialize_outcome(%Outcome{} = o) do
    %{
      "status" => Atom.to_string(o.status),
      "notes" => o.notes,
      "failure_reason" => o.failure_reason
    }
  end

  defp parse_int(val) when is_integer(val), do: val
  defp parse_int(val) when is_binary(val), do: String.to_integer(val)
  defp parse_int(_), do: 4
end
