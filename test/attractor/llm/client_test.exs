defmodule Attractor.LLM.ClientTest do
  use ExUnit.Case, async: true

  alias Attractor.LLM.{Client, FinishReason, Message, Request, Response, Usage}
  alias Attractor.LLM.Error.ConfigurationError

  defmodule MockProvider do
    @behaviour Attractor.LLM.Provider

    @impl true
    def name, do: "mock"

    @impl true
    def complete(_config, %Request{} = _request) do
      {:ok,
       %Response{
         id: "resp_mock",
         model: "mock-model",
         provider: "mock",
         message: Message.assistant("Mock response"),
         finish_reason: FinishReason.new(:stop),
         usage: %Usage{input_tokens: 10, output_tokens: 5, total_tokens: 15}
       }}
    end

    @impl true
    def stream(_config, %Request{} = _request) do
      {:ok, Stream.map([], & &1)}
    end
  end

  describe "start_link/1" do
    test "starts with providers" do
      {:ok, pid} =
        Client.start_link(
          providers: %{"mock" => {MockProvider, %{api_key: "test"}}},
          default_provider: "mock"
        )

      assert Process.alive?(pid)
    end
  end

  describe "complete/2" do
    test "routes to the correct provider" do
      {:ok, client} =
        Client.start_link(
          providers: %{"mock" => {MockProvider, %{api_key: "test"}}},
          default_provider: "mock"
        )

      request = %Request{model: "mock-model", messages: [Message.user("Hello")]}
      assert {:ok, %Response{provider: "mock"}} = Client.complete(client, request)
    end

    test "uses explicit provider from request" do
      {:ok, client} =
        Client.start_link(
          providers: %{"mock" => {MockProvider, %{api_key: "test"}}},
          default_provider: "mock"
        )

      request = %Request{model: "mock-model", messages: [Message.user("Hello")], provider: "mock"}
      assert {:ok, %Response{}} = Client.complete(client, request)
    end

    test "raises ConfigurationError for unknown provider" do
      {:ok, client} =
        Client.start_link(
          providers: %{"mock" => {MockProvider, %{api_key: "test"}}},
          default_provider: "mock"
        )

      request = %Request{model: "test", messages: [Message.user("Hello")], provider: "unknown"}

      assert_raise ConfigurationError, fn ->
        Client.complete(client, request)
      end
    end
  end

  describe "middleware" do
    test "middleware can modify responses" do
      middleware = fn request, next ->
        case next.(request) do
          {:ok, response} ->
            {:ok, %{response | id: "modified"}}

          error ->
            error
        end
      end

      {:ok, client} =
        Client.start_link(
          providers: %{"mock" => {MockProvider, %{api_key: "test"}}},
          default_provider: "mock",
          middleware: [middleware]
        )

      request = %Request{model: "mock-model", messages: [Message.user("Hello")]}
      assert {:ok, %Response{id: "modified"}} = Client.complete(client, request)
    end
  end

  describe "register_provider/3" do
    test "dynamically registers a provider" do
      {:ok, client} = Client.start_link(providers: %{})

      Client.register_provider(client, "mock", {MockProvider, %{api_key: "test"}})

      request = %Request{model: "mock-model", messages: [Message.user("Hello")], provider: "mock"}
      assert {:ok, %Response{}} = Client.complete(client, request)
    end
  end
end
