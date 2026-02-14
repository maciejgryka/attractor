defmodule Attractor.LLM.Provider.Util.HTTP do
  @moduledoc """
  HTTP helpers wrapping Req for provider adapters.
  """

  @doc """
  POST JSON to an endpoint and return the parsed response body.
  """
  @spec post_json(String.t(), map(), keyword()) :: {:ok, map()} | {:error, Exception.t()}
  def post_json(url, body, opts \\ []) do
    headers = Keyword.get(opts, :headers, %{})
    timeout = Keyword.get(opts, :timeout, 120_000)

    req =
      Req.new(
        url: url,
        method: :post,
        json: body,
        headers: headers,
        receive_timeout: timeout,
        connect_options: [timeout: Keyword.get(opts, :connect_timeout, 10_000)],
        retry: false
      )

    case Req.request(req) do
      {:ok, %Req.Response{status: status, body: body, headers: resp_headers}}
      when status in 200..299 ->
        {:ok, %{status: status, body: body, headers: resp_headers}}

      {:ok, %Req.Response{status: status, body: body, headers: resp_headers}} ->
        {:error, %{status: status, body: body, headers: resp_headers}}

      {:error, %Req.TransportError{reason: :timeout}} ->
        {:error, %Attractor.LLM.Error.RequestTimeoutError{message: "Request timed out"}}

      {:error, %Req.TransportError{reason: reason}} ->
        {:error, %Attractor.LLM.Error.NetworkError{message: "Network error: #{inspect(reason)}"}}

      {:error, exception} ->
        {:error,
         %Attractor.LLM.Error.NetworkError{message: "Request failed: #{inspect(exception)}"}}
    end
  end

  @doc """
  POST JSON to an endpoint and stream the response body via SSE.
  Returns `{:ok, stream}` where stream is an enumerable of binary chunks.
  """
  @spec post_stream(String.t(), map(), keyword()) ::
          {:ok, Enumerable.t()} | {:error, Exception.t()}
  def post_stream(url, body, opts \\ []) do
    headers = Keyword.get(opts, :headers, %{})
    timeout = Keyword.get(opts, :timeout, 120_000)

    stream =
      Stream.resource(
        fn ->
          req =
            Req.new(
              url: url,
              method: :post,
              json: body,
              headers: headers,
              receive_timeout: timeout,
              connect_options: [timeout: Keyword.get(opts, :connect_timeout, 10_000)],
              retry: false,
              into: :self
            )

          case Req.request(req) do
            {:ok, resp} -> {:streaming, resp}
            {:error, err} -> {:error, err}
          end
        end,
        fn
          {:error, err} ->
            {:halt, {:error, err}}

          {:streaming, resp} ->
            ref = resp.body

            receive do
              {^ref, {:data, data}} ->
                {[data], {:streaming, resp}}

              {^ref, :done} ->
                {:halt, :done}

              {^ref, {:error, reason}} ->
                {:halt, {:error, reason}}
            after
              timeout ->
                {:halt, {:timeout, ref}}
            end

          :done ->
            {:halt, :done}

          {:timeout, _ref} ->
            {:halt, :done}
        end,
        fn
          {:streaming, resp} ->
            ref = resp.body
            # Cancel any remaining messages
            Process.demonitor(ref, [:flush])

          _ ->
            :ok
        end
      )

    {:ok, stream}
  end

  @doc "Extract Retry-After header value as float seconds."
  @spec extract_retry_after(%{headers: map()}) :: float() | nil
  def extract_retry_after(%{headers: headers}) do
    case get_header(headers, "retry-after") do
      nil ->
        nil

      value ->
        case Float.parse(value) do
          {f, _} -> f
          :error -> nil
        end
    end
  end

  defp get_header(headers, name) when is_map(headers) do
    case Map.get(headers, name) do
      [value | _] -> value
      value when is_binary(value) -> value
      _ -> nil
    end
  end

  defp get_header(headers, name) when is_list(headers) do
    Enum.find_value(headers, fn
      {^name, value} -> value
      _ -> nil
    end)
  end

  defp get_header(_, _), do: nil
end
