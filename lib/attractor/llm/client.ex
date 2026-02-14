defmodule Attractor.LLM.Client do
  @moduledoc """
  Core Client GenServer. Holds provider registry, routes requests by provider,
  applies middleware. Does NOT serialize HTTP calls through the GenServer --
  only config lookup is serialized.
  """

  use GenServer

  alias Attractor.LLM.Error.ConfigurationError
  alias Attractor.LLM.{Middleware, Request}

  @type provider_entry :: {module(), map()}
  @type state :: %{
          providers: %{String.t() => provider_entry()},
          default_provider: String.t() | nil,
          middleware: [Middleware.middleware_fn()]
        }

  # --- Public API ---

  @doc "Start a Client GenServer."
  def start_link(opts \\ []) do
    name = Keyword.get(opts, :name)
    providers = Keyword.get(opts, :providers, %{})
    default_provider = Keyword.get(opts, :default_provider)
    middleware = Keyword.get(opts, :middleware, [])

    init_state = %{
      providers: providers,
      default_provider: default_provider || first_provider_name(providers),
      middleware: middleware
    }

    if name do
      GenServer.start_link(__MODULE__, init_state, name: name)
    else
      GenServer.start_link(__MODULE__, init_state)
    end
  end

  @doc """
  Create a Client from environment variables.
  Only providers whose API keys are present are registered.
  """
  @spec from_env(keyword()) :: {:ok, pid()} | {:error, any()}
  def from_env(opts \\ []) do
    providers = build_providers_from_env()

    if providers == %{} do
      {:error, %ConfigurationError{message: "No LLM provider API keys found in environment"}}
    else
      start_link(
        providers: providers,
        middleware: Keyword.get(opts, :middleware, []),
        name: Keyword.get(opts, :name)
      )
    end
  end

  @doc "Send a blocking request to the resolved provider."
  @spec complete(GenServer.server(), Request.t()) :: {:ok, any()} | {:error, Exception.t()}
  def complete(client, %Request{} = request) do
    {provider_mod, config, middleware} = resolve(client, request)

    wrapped =
      Middleware.compose(middleware, fn req ->
        provider_mod.complete(config, req)
      end)

    wrapped.(request)
  end

  @doc "Send a streaming request to the resolved provider."
  @spec stream(GenServer.server(), Request.t()) :: {:ok, Enumerable.t()} | {:error, Exception.t()}
  def stream(client, %Request{} = request) do
    {provider_mod, config, middleware} = resolve(client, request)

    # For streaming, middleware wraps the initial call
    wrapped =
      Middleware.compose(middleware, fn req ->
        provider_mod.stream(config, req)
      end)

    wrapped.(request)
  end

  @doc "Register a new provider adapter."
  def register_provider(client, name, {module, config}) do
    GenServer.call(client, {:register_provider, name, {module, config}})
  end

  @doc "Set the default provider."
  def set_default_provider(client, name) do
    GenServer.call(client, {:set_default_provider, name})
  end

  # --- GenServer Callbacks ---

  @impl true
  def init(state), do: {:ok, state}

  @impl true
  def handle_call(:get_state, _from, state) do
    {:reply, state, state}
  end

  @impl true
  def handle_call({:resolve, provider_name}, _from, state) do
    case Map.get(state.providers, provider_name) do
      nil ->
        {:reply,
         {:error, %ConfigurationError{message: "Provider '#{provider_name}' not registered"}},
         state}

      {mod, config} ->
        {:reply, {:ok, mod, config, state.middleware}, state}
    end
  end

  @impl true
  def handle_call({:register_provider, name, entry}, _from, state) do
    new_state = %{state | providers: Map.put(state.providers, name, entry)}

    new_state =
      if state.default_provider == nil do
        %{new_state | default_provider: name}
      else
        new_state
      end

    {:reply, :ok, new_state}
  end

  @impl true
  def handle_call({:set_default_provider, name}, _from, state) do
    {:reply, :ok, %{state | default_provider: name}}
  end

  # --- Private ---

  defp resolve(client, %Request{provider: provider}) do
    provider_name = provider || get_default_provider(client)

    case GenServer.call(client, {:resolve, provider_name}) do
      {:ok, mod, config, middleware} -> {mod, config, middleware}
      {:error, error} -> raise error
    end
  end

  defp get_default_provider(client) do
    state = GenServer.call(client, :get_state)

    case state.default_provider do
      nil ->
        raise %ConfigurationError{
          message: "No default provider configured and no provider specified in request"
        }

      name ->
        name
    end
  end

  defp build_providers_from_env do
    providers = %{}

    providers =
      case System.get_env("ANTHROPIC_API_KEY") do
        nil ->
          providers

        key ->
          config = %{
            api_key: key,
            base_url: System.get_env("ANTHROPIC_BASE_URL")
          }

          Map.put(providers, "anthropic", {Attractor.LLM.Provider.Anthropic, config})
      end

    providers =
      case System.get_env("OPENAI_API_KEY") do
        nil ->
          providers

        key ->
          config = %{
            api_key: key,
            base_url: System.get_env("OPENAI_BASE_URL"),
            org_id: System.get_env("OPENAI_ORG_ID"),
            project_id: System.get_env("OPENAI_PROJECT_ID")
          }

          Map.put(providers, "openai", {Attractor.LLM.Provider.OpenAI, config})
      end

    providers =
      case System.get_env("GEMINI_API_KEY") || System.get_env("GOOGLE_API_KEY") do
        nil ->
          providers

        key ->
          config = %{
            api_key: key,
            base_url: System.get_env("GEMINI_BASE_URL")
          }

          Map.put(providers, "gemini", {Attractor.LLM.Provider.Gemini, config})
      end

    providers
  end

  defp first_provider_name(providers) when map_size(providers) == 0, do: nil

  defp first_provider_name(providers) do
    providers |> Map.keys() |> List.first()
  end
end
