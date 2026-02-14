defmodule Attractor.LLM.Catalog do
  @moduledoc """
  Advisory model catalog. Ships with known models from `priv/models.json`.
  The catalog is advisory, not restrictive -- unknown model strings pass through.
  """

  alias Attractor.LLM.ModelInfo

  @models_path Path.join(:code.priv_dir(:attractor), "models.json")
  @external_resource @models_path

  @models (case File.read(@models_path) do
             {:ok, json} ->
               Jason.decode!(json)
               |> Enum.map(fn m ->
                 %ModelInfo{
                   id: m["id"],
                   provider: m["provider"],
                   display_name: m["display_name"],
                   context_window: m["context_window"],
                   max_output: m["max_output"],
                   supports_tools: m["supports_tools"] || false,
                   supports_vision: m["supports_vision"] || false,
                   supports_reasoning: m["supports_reasoning"] || false,
                   input_cost_per_million: m["input_cost_per_million"],
                   output_cost_per_million: m["output_cost_per_million"],
                   aliases: m["aliases"] || []
                 }
               end)

             {:error, _} ->
               []
           end)

  @doc "Returns the catalog entry for a model by ID or alias, or nil if unknown."
  @spec get_model_info(String.t()) :: ModelInfo.t() | nil
  def get_model_info(model_id) do
    Enum.find(@models, fn m ->
      m.id == model_id or model_id in m.aliases
    end)
  end

  @doc "Returns all known models, optionally filtered by provider."
  @spec list_models(String.t() | nil) :: [ModelInfo.t()]
  def list_models(nil), do: @models

  def list_models(provider) do
    Enum.filter(@models, &(&1.provider == provider))
  end

  @doc """
  Returns the newest/best model for a provider, optionally filtered by capability.
  Capabilities: "reasoning", "vision", "tools".
  """
  @spec get_latest_model(String.t(), String.t() | nil) :: ModelInfo.t() | nil
  def get_latest_model(provider, capability \\ nil) do
    models = list_models(provider)

    models =
      case capability do
        "reasoning" -> Enum.filter(models, & &1.supports_reasoning)
        "vision" -> Enum.filter(models, & &1.supports_vision)
        "tools" -> Enum.filter(models, & &1.supports_tools)
        _ -> models
      end

    # First model in the catalog is the latest/best for that provider
    List.first(models)
  end
end
