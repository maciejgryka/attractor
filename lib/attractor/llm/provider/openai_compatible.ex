defmodule Attractor.LLM.Provider.OpenAICompatible do
  @moduledoc """
  OpenAI-compatible Chat Completions API adapter for third-party endpoints
  (vLLM, Ollama, Together AI, Groq, etc.).

  Uses `/v1/chat/completions` instead of the Responses API.
  Does NOT support reasoning tokens, built-in tools, or other Responses API features.
  """

  @behaviour Attractor.LLM.Provider

  alias Attractor.LLM.{
    Request,
    Response,
    Message,
    ContentPart,
    FinishReason,
    Usage,
    StreamEvent
  }

  alias Attractor.LLM.Provider.Util.{HTTP, SSE}
  alias Attractor.LLM.Error.Classifier

  @type config :: %{
          :api_key => String.t(),
          :base_url => String.t(),
          optional(:default_headers) => map(),
          optional(:timeout) => non_neg_integer()
        }

  @impl true
  def name, do: "openai_compatible"

  @impl true
  def complete(config, %Request{} = request) do
    url = build_url(config, "/v1/chat/completions")
    body = build_request_body(request)
    headers = build_headers(config)

    case HTTP.post_json(url, body, headers: headers, timeout: config[:timeout] || 120_000) do
      {:ok, %{status: status, body: resp_body, headers: resp_headers}} when status in 200..299 ->
        {:ok, parse_response(resp_body, request, resp_headers)}

      {:ok, %{status: status, body: resp_body, headers: resp_headers}} ->
        retry_after = HTTP.extract_retry_after(%{headers: resp_headers})
        {:error, Classifier.from_http(status, resp_body, name(), retry_after: retry_after)}

      {:error, error} ->
        {:error, error}
    end
  end

  @impl true
  def stream(config, %Request{} = request) do
    url = build_url(config, "/v1/chat/completions")
    body = build_request_body(request) |> Map.put("stream", true)
    headers = build_headers(config)

    {:ok, chunk_stream} =
      HTTP.post_stream(url, body, headers: headers, timeout: config[:timeout] || 120_000)

    event_stream =
      chunk_stream
      |> SSE.parse_stream()
      |> Stream.flat_map(&translate_sse_event/1)

    {:ok, event_stream}
  end

  # --- Request Building ---

  defp build_url(config, path) do
    base = String.trim_trailing(config.base_url, "/")
    base <> path
  end

  defp build_headers(config) do
    headers = %{
      "authorization" => "Bearer #{config.api_key}",
      "content-type" => "application/json"
    }

    Map.merge(headers, config[:default_headers] || %{})
  end

  defp build_request_body(%Request{} = request) do
    messages = translate_messages(request.messages)

    body = %{"model" => request.model, "messages" => messages}

    body = if request.max_tokens, do: Map.put(body, "max_tokens", request.max_tokens), else: body

    body =
      if request.temperature, do: Map.put(body, "temperature", request.temperature), else: body

    body = if request.top_p, do: Map.put(body, "top_p", request.top_p), else: body

    body =
      if request.stop_sequences, do: Map.put(body, "stop", request.stop_sequences), else: body

    body = add_tools(body, request)
    body = add_tool_choice(body, request)
    body = add_response_format(body, request)

    body
  end

  defp translate_messages(messages) do
    Enum.map(messages, &translate_message/1)
  end

  defp translate_message(%Message{role: :system} = msg) do
    %{"role" => "system", "content" => Message.text(msg)}
  end

  defp translate_message(%Message{role: :developer} = msg) do
    %{"role" => "developer", "content" => Message.text(msg)}
  end

  defp translate_message(%Message{role: :user} = msg) do
    content =
      Enum.map(msg.content, fn part ->
        case part.kind do
          :text ->
            %{"type" => "text", "text" => part.text}

          :image ->
            url =
              if part.image[:data] do
                media_type = part.image[:media_type] || "image/png"
                "data:#{media_type};base64,#{Base.encode64(part.image[:data])}"
              else
                part.image[:url]
              end

            %{"type" => "image_url", "image_url" => %{"url" => url}}

          _ ->
            %{"type" => "text", "text" => inspect(part)}
        end
      end)

    %{"role" => "user", "content" => content}
  end

  defp translate_message(%Message{role: :assistant} = msg) do
    text = Message.text(msg)
    tool_calls = msg.content |> Enum.filter(&(&1.kind == :tool_call))

    message = %{"role" => "assistant"}

    message = if text != "", do: Map.put(message, "content", text), else: message

    if tool_calls != [] do
      tcs =
        Enum.map(tool_calls, fn part ->
          tc = part.tool_call
          args = if is_map(tc.arguments), do: Jason.encode!(tc.arguments), else: tc.arguments

          %{
            "id" => tc.id,
            "type" => "function",
            "function" => %{"name" => tc.name, "arguments" => args}
          }
        end)

      Map.put(message, "tool_calls", tcs)
    else
      message
    end
  end

  defp translate_message(%Message{role: :tool} = msg) do
    [part | _] = msg.content

    content =
      if part.kind == :tool_result do
        case part.tool_result.content do
          c when is_binary(c) -> c
          c -> Jason.encode!(c)
        end
      else
        Message.text(msg)
      end

    %{"role" => "tool", "tool_call_id" => msg.tool_call_id || "", "content" => content}
  end

  defp add_tools(body, %{tools: nil}), do: body
  defp add_tools(body, %{tools: []}), do: body

  defp add_tools(body, %{tools: tools}) do
    translated =
      Enum.map(tools, fn tool ->
        %{
          "type" => "function",
          "function" => %{
            "name" => tool.name,
            "description" => tool.description,
            "parameters" => tool.parameters
          }
        }
      end)

    Map.put(body, "tools", translated)
  end

  defp add_tool_choice(body, %{tool_choice: nil}), do: body

  defp add_tool_choice(body, %{tool_choice: %{mode: :auto}}),
    do: Map.put(body, "tool_choice", "auto")

  defp add_tool_choice(body, %{tool_choice: %{mode: :none}}),
    do: Map.put(body, "tool_choice", "none")

  defp add_tool_choice(body, %{tool_choice: %{mode: :required}}),
    do: Map.put(body, "tool_choice", "required")

  defp add_tool_choice(body, %{tool_choice: %{mode: :named, tool_name: name}}) do
    Map.put(body, "tool_choice", %{"type" => "function", "function" => %{"name" => name}})
  end

  defp add_response_format(body, %{response_format: nil}), do: body

  defp add_response_format(body, %{response_format: %{type: :json}}) do
    Map.put(body, "response_format", %{"type" => "json_object"})
  end

  defp add_response_format(body, %{response_format: %{type: :json_schema, json_schema: schema}}) do
    Map.put(body, "response_format", %{
      "type" => "json_schema",
      "json_schema" => %{"name" => "response", "schema" => schema}
    })
  end

  defp add_response_format(body, _), do: body

  # --- Response Parsing ---

  defp parse_response(body, request, _resp_headers) do
    choice = List.first(body["choices"] || []) || %{}
    msg = choice["message"] || %{}

    content_parts = parse_message_content(msg)

    message = %Message{role: :assistant, content: content_parts}

    %Response{
      id: body["id"] || "",
      model: body["model"] || request.model,
      provider: name(),
      message: message,
      finish_reason: map_finish_reason(choice["finish_reason"], content_parts),
      usage: parse_usage(body["usage"]),
      raw: body,
      warnings: []
    }
  end

  defp parse_message_content(msg) do
    text_parts = if msg["content"], do: [ContentPart.text(msg["content"])], else: []

    tool_call_parts =
      (msg["tool_calls"] || [])
      |> Enum.map(fn tc ->
        args =
          case Jason.decode(tc["function"]["arguments"] || "{}") do
            {:ok, parsed} -> parsed
            {:error, _} -> %{}
          end

        ContentPart.tool_call(tc["id"], tc["function"]["name"], args)
      end)

    text_parts ++ tool_call_parts
  end

  defp parse_usage(nil), do: %Usage{}

  defp parse_usage(usage) do
    input = usage["prompt_tokens"] || 0
    output = usage["completion_tokens"] || 0

    %Usage{
      input_tokens: input,
      output_tokens: output,
      total_tokens: input + output,
      raw: usage
    }
  end

  defp map_finish_reason("stop", _), do: FinishReason.new(:stop, "stop")
  defp map_finish_reason("length", _), do: FinishReason.new(:length, "length")
  defp map_finish_reason("tool_calls", _), do: FinishReason.new(:tool_calls, "tool_calls")

  defp map_finish_reason("content_filter", _),
    do: FinishReason.new(:content_filter, "content_filter")

  defp map_finish_reason(nil, parts) do
    if Enum.any?(parts, &(&1.kind == :tool_call)) do
      FinishReason.new(:tool_calls, nil)
    else
      FinishReason.new(:stop, nil)
    end
  end

  defp map_finish_reason(other, _), do: FinishReason.new(:other, other)

  # --- Streaming Translation ---

  defp translate_sse_event({_event_type, data}) do
    if data == "[DONE]" do
      []
    else
      case Jason.decode(data) do
        {:ok, json} -> translate_chat_completion_chunk(json)
        {:error, _} -> []
      end
    end
  end

  defp translate_chat_completion_chunk(json) do
    choice = List.first(json["choices"] || []) || %{}
    delta = choice["delta"] || %{}

    events = []

    events =
      if delta["content"] do
        events ++ [%StreamEvent{type: :text_delta, delta: delta["content"]}]
      else
        events
      end

    events =
      Enum.reduce(delta["tool_calls"] || [], events, fn tc, acc ->
        if tc["function"]["name"] do
          args =
            case Jason.decode(tc["function"]["arguments"] || "{}") do
              {:ok, parsed} -> parsed
              {:error, _} -> %{}
            end

          call = %{id: tc["id"], name: tc["function"]["name"], arguments: args}
          acc ++ [%StreamEvent{type: :tool_call_start, tool_call: call}]
        else
          raw_args = tc["function"]["arguments"] || ""
          call = %{id: tc["id"], raw_arguments: raw_args}
          acc ++ [%StreamEvent{type: :tool_call_delta, tool_call: call}]
        end
      end)

    # Check for finish
    events =
      if choice["finish_reason"] do
        usage = if json["usage"], do: parse_usage(json["usage"]), else: nil

        events ++
          [
            %StreamEvent{
              type: :finish,
              finish_reason: map_finish_reason(choice["finish_reason"], []),
              usage: usage
            }
          ]
      else
        events
      end

    events
  end
end
