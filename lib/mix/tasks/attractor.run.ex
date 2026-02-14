defmodule Mix.Tasks.Attractor.Run do
  @moduledoc """
  Runs an Attractor pipeline from a DOT file.

  ## Usage

      mix attractor.run pipeline.dot [options]

  ## Options

    - `--working-dir`, `-d` — working directory for agent operations (default: current dir)
    - `--logs-dir`, `-l` — directory for pipeline logs (default: auto-generated temp dir)
    - `--backend` — codergen backend: "agent" (full agent loop) or "llm" (single LLM call).
      Default: "agent"
    - `--interviewer` — human-in-the-loop mode: "auto" (auto-approve), "console" (interactive),
      "queue" (pre-filled). Default: "console"
    - `--validate-only` — parse and validate the pipeline without running it
    - `--verbose`, `-v` — print detailed execution info

  ## Examples

      # Run a pipeline in the current directory
      mix attractor.run my_pipeline.dot

      # Run against a specific codebase
      mix attractor.run my_pipeline.dot --working-dir /path/to/project

      # Validate without running
      mix attractor.run my_pipeline.dot --validate-only

      # Auto-approve all human gates (CI mode)
      mix attractor.run my_pipeline.dot --interviewer auto
  """

  use Mix.Task

  alias Attractor.Pipeline
  alias Attractor.Pipeline.RunnerConfig
  alias Attractor.Pipeline.Validation.Diagnostic

  @switches [
    working_dir: :string,
    logs_dir: :string,
    backend: :string,
    interviewer: :string,
    validate_only: :boolean,
    verbose: :boolean
  ]

  @aliases [
    d: :working_dir,
    l: :logs_dir,
    v: :verbose
  ]

  @impl Mix.Task
  def run(args) do
    {opts, positional, _} = OptionParser.parse(args, switches: @switches, aliases: @aliases)

    case positional do
      [dot_file] ->
        run_pipeline(dot_file, opts)

      [] ->
        Mix.shell().error("Usage: mix attractor.run <pipeline.dot> [options]")
        exit({:shutdown, 1})

      _ ->
        Mix.shell().error("Expected exactly one pipeline file, got: #{inspect(positional)}")
        exit({:shutdown, 1})
    end
  end

  defp run_pipeline(dot_file, opts) do
    unless File.exists?(dot_file) do
      Mix.shell().error("Pipeline file not found: #{dot_file}")
      exit({:shutdown, 1})
    end

    dot_source = File.read!(dot_file)
    verbose = Keyword.get(opts, :verbose, false)

    # Parse and validate
    log(verbose, "Parsing #{dot_file}...")

    case Pipeline.prepare(dot_source) do
      {:ok, graph, diagnostics} ->
        print_diagnostics(diagnostics)

        if has_errors?(diagnostics) do
          Mix.shell().error("Pipeline has validation errors. Fix them before running.")
          exit({:shutdown, 1})
        end

        if Keyword.get(opts, :validate_only, false) do
          Mix.shell().info("Pipeline is valid. #{map_size(graph.nodes)} nodes, #{length(graph.edges)} edges.")
        else
          execute_pipeline(dot_source, graph, opts, verbose)
        end

      {:error, reason} ->
        Mix.shell().error("Failed to parse pipeline: #{inspect(reason)}")
        exit({:shutdown, 1})
    end
  end

  defp execute_pipeline(dot_source, graph, opts, verbose) do
    # Start the application (needed for supervisors, registries, etc.)
    Mix.Task.run("app.start")

    log(verbose, "Setting up pipeline config...")

    backend_type = Keyword.get(opts, :backend, "agent")
    interviewer = resolve_interviewer(Keyword.get(opts, :interviewer, "console"))

    config_opts = [
      working_dir: Keyword.get(opts, :working_dir, File.cwd!()),
      logs_root: Keyword.get(opts, :logs_dir),
      interviewer: interviewer
    ]

    config_fn = if backend_type == "llm", do: &RunnerConfig.llm_config/1, else: &RunnerConfig.agent_config/1

    case config_fn.(config_opts) do
      {:ok, config} ->
        node_count = map_size(graph.nodes)
        edge_count = length(graph.edges)
        goal = Map.get(graph.attrs, "goal", "(no goal set)")

        Mix.shell().info("Running pipeline: #{graph.id}")
        Mix.shell().info("  Goal: #{goal}")
        Mix.shell().info("  Nodes: #{node_count}, Edges: #{edge_count}")
        Mix.shell().info("  Backend: #{backend_type}, Interviewer: #{Keyword.get(opts, :interviewer, "console")}")
        Mix.shell().info("  Working dir: #{Keyword.get(opts, :working_dir, File.cwd!())}")
        Mix.shell().info("  Logs: #{config.logs_root}")
        Mix.shell().info("")

        case Pipeline.run(dot_source, config) do
          {:ok, outcome, final_context} ->
            Mix.shell().info("")
            Mix.shell().info("Pipeline completed!")
            Mix.shell().info("  Status: #{outcome.status}")

            if outcome.notes != "" do
              Mix.shell().info("  Notes: #{outcome.notes}")
            end

            log(verbose, "  Completed nodes: #{inspect(Map.keys(final_context.values))}")
            Mix.shell().info("  Logs written to: #{config.logs_root}")

          {:error, {:validation_errors, diags}} ->
            print_diagnostics(diags)
            Mix.shell().error("Pipeline failed validation.")
            exit({:shutdown, 1})

          {:error, reason} ->
            Mix.shell().error("Pipeline failed: #{inspect(reason)}")
            exit({:shutdown, 1})
        end

      {:error, reason} ->
        Mix.shell().error("Failed to configure pipeline: #{inspect(reason)}")
        Mix.shell().info("")
        Mix.shell().info("Make sure you have the required API keys set:")
        Mix.shell().info("  export ANTHROPIC_API_KEY=sk-ant-...")
        Mix.shell().info("  export OPENAI_API_KEY=sk-...")
        Mix.shell().info("  export GEMINI_API_KEY=...")
        exit({:shutdown, 1})
    end
  end

  defp resolve_interviewer("auto"), do: Attractor.Pipeline.Interviewer.AutoApprove
  defp resolve_interviewer("console"), do: Attractor.Pipeline.Interviewer.Console
  defp resolve_interviewer("queue"), do: Attractor.Pipeline.Interviewer.Queue
  defp resolve_interviewer(other) do
    Mix.shell().error("Unknown interviewer: #{other}. Use: auto, console, or queue")
    exit({:shutdown, 1})
  end

  defp print_diagnostics(diagnostics) do
    Enum.each(diagnostics, fn %Diagnostic{severity: severity, message: message} = diag ->
      prefix =
        case severity do
          :error -> "ERROR"
          :warning -> "WARN "
          :info -> "INFO "
        end

      node_info = if diag.node_id, do: " [#{diag.node_id}]", else: ""
      Mix.shell().info("  #{prefix}#{node_info}: #{message}")
    end)
  end

  defp has_errors?(diagnostics) do
    Enum.any?(diagnostics, &(&1.severity == :error))
  end

  defp log(true, message), do: Mix.shell().info(message)
  defp log(false, _message), do: :ok
end
