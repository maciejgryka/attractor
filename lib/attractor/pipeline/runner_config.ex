defmodule Attractor.Pipeline.RunnerConfig do
  @moduledoc """
  Convenience functions to set up a pipeline run with an LLM-backed Codergen backend.

  Provides helpers to build a `Pipeline.Config` with:
  - Working directory for the agent
  - LLM provider configuration (API keys from env vars)
  - Default backend selection (AgentBackend or LlmBackend)
  - Interviewer choice
  """

  alias Attractor.LLM.Client
  alias Attractor.Pipeline.Config
  alias Attractor.Pipeline.Handler.CodergenBackend.{AgentBackend, LlmBackend}

  @doc """
  Build a pipeline Config with the AgentBackend (full agent loop with tools).

  ## Options

    - `:working_dir` — working directory for agent file/shell operations (default: cwd)
    - `:logs_root` — directory for pipeline logs (default: temp dir)
    - `:llm_client` — pre-started LLM Client pid (default: created from env vars)
    - `:interviewer` — module implementing the Interviewer behaviour (default: nil)
    - `:interviewer_opts` — options for the interviewer (default: [])
    - `:handler_overrides` — map of node type to handler module overrides
  """
  @spec agent_config(keyword()) :: {:ok, Config.t()} | {:error, term()}
  def agent_config(opts \\ []) do
    build_config(AgentBackend, opts)
  end

  @doc """
  Build a pipeline Config with the LlmBackend (single LLM call, no tools).

  Accepts the same options as `agent_config/1`.
  """
  @spec llm_config(keyword()) :: {:ok, Config.t()} | {:error, term()}
  def llm_config(opts \\ []) do
    build_config(LlmBackend, opts)
  end

  defp build_config(backend_module, opts) do
    working_dir = Keyword.get(opts, :working_dir, File.cwd!())
    logs_root = Keyword.get(opts, :logs_root, default_logs_root())

    case resolve_llm_client(opts) do
      {:ok, client} ->
        config = %Config{
          logs_root: logs_root,
          backend: backend_module,
          interviewer: Keyword.get(opts, :interviewer),
          interviewer_opts: Keyword.get(opts, :interviewer_opts, []),
          handler_overrides: Keyword.get(opts, :handler_overrides, %{}),
          initial_context: %{
            "__working_dir__" => working_dir,
            "__llm_client__" => client
          }
        }

        {:ok, config}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp resolve_llm_client(opts) do
    case Keyword.get(opts, :llm_client) do
      nil -> Client.from_env()
      client -> {:ok, client}
    end
  end

  defp default_logs_root do
    Path.join(System.tmp_dir!(), "attractor_run_#{:rand.uniform(1_000_000)}")
  end
end
