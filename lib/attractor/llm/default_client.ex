defmodule Attractor.LLM.DefaultClient do
  @moduledoc """
  Module-level default client. Lazily initialized from environment variables
  on first use. Can be overridden via `set_default_client/1`.
  """

  use GenServer

  alias Attractor.LLM.Client

  @name __MODULE__

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: @name)
  end

  @doc "Get or lazily create the default client."
  @spec get() :: pid() | nil
  def get do
    GenServer.call(@name, :get)
  end

  @doc "Override the default client with a custom one."
  @spec set(pid()) :: :ok
  def set(client_pid) do
    GenServer.call(@name, {:set, client_pid})
  end

  # --- GenServer Callbacks ---

  @impl true
  def init(_opts) do
    {:ok, %{client: nil}}
  end

  @impl true
  def handle_call(:get, _from, %{client: nil} = state) do
    case Client.from_env() do
      {:ok, pid} ->
        {:reply, pid, %{state | client: pid}}

      {:error, _reason} ->
        {:reply, nil, state}
    end
  end

  def handle_call(:get, _from, %{client: client} = state) do
    if Process.alive?(client) do
      {:reply, client, state}
    else
      # Client died, try to reinitialize
      case Client.from_env() do
        {:ok, pid} -> {:reply, pid, %{state | client: pid}}
        {:error, _} -> {:reply, nil, %{state | client: nil}}
      end
    end
  end

  @impl true
  def handle_call({:set, client_pid}, _from, state) do
    {:reply, :ok, %{state | client: client_pid}}
  end
end
