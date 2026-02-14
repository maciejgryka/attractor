defmodule Attractor.Pipeline.Handler.CodergenHandler do
  @moduledoc """
  LLM code generation handler (box shape). Delegates to a CodergenBackend behaviour.
  """
  @behaviour Attractor.Pipeline.Handler

  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.State.{Context, Outcome}

  @callback run(any(), String.t(), Context.t()) :: String.t() | Outcome.t()

  @impl true
  def execute(node, context, graph, logs_root) do
    # 1. Build prompt
    prompt =
      case node.prompt do
        "" -> node.label
        p -> p
      end

    prompt = expand_variables(prompt, graph, context)

    # 2. Write prompt to logs
    stage_dir = Path.join(logs_root, node.id)
    File.mkdir_p(stage_dir)
    File.write(Path.join(stage_dir, "prompt.md"), prompt)

    # 3. Call backend
    # Default to AgentBackend if an LLM client is available, otherwise simulate
    backend =
      Context.get(context, "internal.backend") ||
        if Context.get(context, "__llm_client__") do
          Attractor.Pipeline.Handler.CodergenBackend.AgentBackend
        end

    # Pass logs_root through context so the backend can write logs
    context = Context.set(context, "__logs_root__", logs_root)

    {response_text, outcome} =
      if backend do
        try do
          case backend.run(node, prompt, context) do
            %Outcome{} = outcome ->
              write_status(stage_dir, outcome)
              {nil, outcome}

            result ->
              {to_string(result), nil}
          end
        rescue
          e ->
            {nil, Outcome.fail(Exception.message(e))}
        end
      else
        {"[Simulated] Response for stage: #{node.id}", nil}
      end

    if outcome do
      {outcome, context}
    else
      # 4. Write response
      File.write(Path.join(stage_dir, "response.md"), response_text)

      # 5. Build outcome
      outcome =
        Outcome.success(
          notes: "Stage completed: #{node.id}",
          context_updates: %{
            "last_stage" => node.id,
            "last_response" => String.slice(response_text, 0, 200)
          }
        )

      write_status(stage_dir, outcome)
      {outcome, context}
    end
  end

  defp expand_variables(prompt, graph, _context) do
    goal = Graph.goal(graph)
    String.replace(prompt, "$goal", goal)
  end

  defp write_status(stage_dir, outcome) do
    data = %{
      "status" => Atom.to_string(outcome.status),
      "notes" => outcome.notes,
      "failure_reason" => outcome.failure_reason
    }

    File.write(Path.join(stage_dir, "status.json"), Jason.encode!(data))
  end
end
