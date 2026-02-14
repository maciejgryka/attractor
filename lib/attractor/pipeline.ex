defmodule Attractor.Pipeline do
  @moduledoc """
  Facade module for the Attractor Pipeline.

  Provides the high-level API: parse/1, validate/1, prepare/1, run/1, run_async/1.
  """

  alias Attractor.Pipeline.Config
  alias Attractor.Pipeline.DOT.Parser
  alias Attractor.Pipeline.Engine.Runner
  alias Attractor.Pipeline.Graph
  alias Attractor.Pipeline.Graph.Builder
  alias Attractor.Pipeline.State.Outcome
  alias Attractor.Pipeline.Transform.{StylesheetApplication, VariableExpansion}
  alias Attractor.Pipeline.Validation.Validator

  @default_transforms [StylesheetApplication, VariableExpansion]

  @spec parse(String.t()) :: {:ok, Graph.t()} | {:error, String.t()}
  def parse(dot_source) do
    with {:ok, ast} <- Parser.parse(dot_source) do
      {:ok, Builder.build(ast)}
    end
  end

  @spec validate(Graph.t(), [module()]) :: [Attractor.Pipeline.Validation.Diagnostic.t()]
  def validate(%Graph{} = graph, extra_rules \\ []) do
    Validator.validate(graph, extra_rules)
  end

  @spec validate!(Graph.t(), [module()]) :: [Attractor.Pipeline.Validation.Diagnostic.t()]
  def validate!(%Graph{} = graph, extra_rules \\ []) do
    Validator.validate_or_raise!(graph, extra_rules)
  end

  @spec prepare(String.t(), keyword()) :: {:ok, Graph.t(), [any()]} | {:error, any()}
  def prepare(dot_source, opts \\ []) do
    extra_transforms = Keyword.get(opts, :transforms, [])
    extra_rules = Keyword.get(opts, :extra_rules, [])

    with {:ok, graph} <- parse(dot_source) do
      transforms = @default_transforms ++ extra_transforms

      graph =
        Enum.reduce(transforms, graph, fn transform, g ->
          transform.apply(g)
        end)

      diagnostics = validate(graph, extra_rules)
      {:ok, graph, diagnostics}
    end
  end

  @spec run(String.t() | Graph.t(), Config.t() | keyword()) ::
          {:ok, Outcome.t(), any()} | {:error, any()}
  def run(dot_source, config_or_opts \\ [])

  def run(dot_source, config_or_opts) when is_binary(dot_source) do
    config = to_config(config_or_opts)

    with {:ok, graph, diagnostics} <-
           prepare(dot_source, transforms: config.transforms, extra_rules: config.extra_rules) do
      if Validator.has_errors?(diagnostics) do
        {:error, {:validation_errors, diagnostics}}
      else
        Runner.run(graph, config)
      end
    end
  end

  def run(%Graph{} = graph, config_or_opts) do
    config = to_config(config_or_opts)
    Runner.run(graph, config)
  end

  @spec run_async(String.t() | Graph.t(), Config.t() | keyword()) ::
          {:ok, pid()} | {:error, any()}
  def run_async(dot_source, config_or_opts \\ [])

  def run_async(dot_source, config_or_opts) when is_binary(dot_source) do
    config = to_config(config_or_opts)

    with {:ok, graph, diagnostics} <-
           prepare(dot_source, transforms: config.transforms, extra_rules: config.extra_rules) do
      if Validator.has_errors?(diagnostics) do
        {:error, {:validation_errors, diagnostics}}
      else
        Runner.start_link(graph, config)
      end
    end
  end

  def run_async(%Graph{} = graph, config_or_opts) do
    config = to_config(config_or_opts)
    Runner.start_link(graph, config)
  end

  defp to_config(%Config{} = config), do: config

  defp to_config(opts) when is_list(opts) do
    %Config{
      logs_root: Keyword.get(opts, :logs_root, ""),
      interviewer: Keyword.get(opts, :interviewer),
      backend: Keyword.get(opts, :backend),
      transforms: Keyword.get(opts, :transforms, []),
      extra_rules: Keyword.get(opts, :extra_rules, []),
      handler_overrides: Keyword.get(opts, :handler_overrides, %{}),
      initial_context: Keyword.get(opts, :initial_context, %{})
    }
  end
end
