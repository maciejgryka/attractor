defmodule Attractor.LLM.Provider.Anthropic do
  @moduledoc """
  Anthropic Messages API adapter (`/v1/messages`).

  Handles:
  - Strict user/assistant message alternation
  - Thinking blocks with signature round-tripping
  - Automatic cache_control injection
  - Beta headers
  """

  @behaviour Attractor.LLM.Provider

  alias Attractor.LLM.{
    Request,
    Response,
    Message,
    ContentPart,
    FinishReason,
    Usage,
    StreamEvent,
    RateLimitInfo
  }

  alias Attractor.LLM.Provider.Anthropic.CacheInjector
  alias Attractor.LLM.Provider.Util.{HTTP, SSE}
  alias Attractor.LLM.Error.Classifier

  @default_base_url "https://api.anthropic.com"
  @api_version "2023-06-01"

  @type config :: %{
          :api_key => String.t(),
          optional(:base_url) => String.t(),
          optional(:default_headers) => map(),
          optional(:timeout) => non_neg_integer()
        }

  @impl true
  def name, do: "anthropic"

  @impl true
  def complete(config, %Request{} = request) do
    url = build_url(config, "/v1/messages")
    body = build_request_body(request, config)
    headers = build_headers(config, request)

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
    url = build_url(config, "/v1/messages")
    body = build_request_body(request, config) |> Map.put("stream", true)
    headers = build_headers(config, request)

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
    base = config[:base_url] || @default_base_url
    String.trim_trailing(base, "/") <> path
  end

  defp build_headers(config, request) do
    provider_opts = get_in(request.provider_options || %{}, ["anthropic"]) || %{}
    beta_headers = provider_opts["beta_headers"] || []

    # Auto-add prompt caching beta if not disabled
    auto_cache = Map.get(provider_opts, "auto_cache", true)

    beta_headers =
      if auto_cache and "prompt-caching-2024-07-31" not in beta_headers do
        ["prompt-caching-2024-07-31" | beta_headers]
      else
        beta_headers
      end

    headers = %{
      "x-api-key" => config.api_key,
      "anthropic-version" => @api_version,
      "content-type" => "application/json"
    }

    headers =
      if beta_headers != [] do
        Map.put(headers, "anthropic-beta", Enum.join(beta_headers, ","))
      else
        headers
      end

    headers = Map.merge(headers, config[:default_headers] || %{})
    headers
  end

  defp build_request_body(%Request{} = request, _config) do
    {system_blocks, messages} = extract_system_messages(request.messages)

    messages = enforce_alternation(messages)
    messages = translate_messages(messages)

    body = %{
      "model" => request.model,
      "messages" => messages,
      "max_tokens" => request.max_tokens || 4096
    }

    body = if system_blocks != [], do: Map.put(body, "system", system_blocks), else: body

    body =
      if request.temperature, do: Map.put(body, "temperature", request.temperature), else: body

    body = if request.top_p, do: Map.put(body, "top_p", request.top_p), else: body

    body =
      if request.stop_sequences,
        do: Map.put(body, "stop_sequences", request.stop_sequences),
        else: body

    body = add_tools(body, request)
    body = add_tool_choice(body, request)
    body = add_response_format(body, request)
    body = add_thinking(body, request)
    body = apply_provider_options(body, request)

    # Inject cache breakpoints unless disabled
    provider_opts = get_in(request.provider_options || %{}, ["anthropic"]) || %{}
    auto_cache = Map.get(provider_opts, "auto_cache", true)

    if auto_cache do
      CacheInjector.inject(body)
    else
      body
    end
  end

  defp extract_system_messages(messages) do
    {system_msgs, other_msgs} =
      Enum.split_with(messages, fn msg ->
        msg.role in [:system, :developer]
      end)

    system_blocks =
      Enum.flat_map(system_msgs, fn msg ->
        Enum.map(msg.content, fn part ->
          case part.kind do
            :text -> %{"type" => "text", "text" => part.text}
            _ -> %{"type" => "text", "text" => inspect(part)}
          end
        end)
      end)

    {system_blocks, other_msgs}
  end

  defp enforce_alternation(messages) do
    # Anthropic requires strict user/assistant alternation.
    # Merge consecutive same-role messages.
    messages
    |> Enum.reduce([], fn msg, acc ->
      case acc do
        [%{role: role} = prev | rest] when role == msg.role ->
          merged = %{prev | content: prev.content ++ msg.content}
          [merged | rest]

        _ ->
          [msg | acc]
      end
    end)
    |> Enum.reverse()
  end

  defp translate_messages(messages) do
    Enum.map(messages, &translate_message/1)
  end

  defp translate_message(%Message{role: :tool} = msg) do
    # Tool results go in user messages with tool_result content blocks
    content =
      Enum.map(msg.content, fn part ->
        case part.kind do
          :tool_result ->
            result = %{
              "type" => "tool_result",
              "tool_use_id" => part.tool_result.tool_call_id,
              "content" => to_string_content(part.tool_result.content)
            }

            if part.tool_result.is_error do
              Map.put(result, "is_error", true)
            else
              result
            end

          _ ->
            %{"type" => "text", "text" => part.text || inspect(part)}
        end
      end)

    %{"role" => "user", "content" => content}
  end

  defp translate_message(%Message{role: :assistant} = msg) do
    content =
      Enum.map(msg.content, fn part ->
        case part.kind do
          :text ->
            %{"type" => "text", "text" => part.text}

          :tool_call ->
            tc = part.tool_call
            args = if is_binary(tc.arguments), do: Jason.decode!(tc.arguments), else: tc.arguments
            %{"type" => "tool_use", "id" => tc.id, "name" => tc.name, "input" => args}

          :thinking ->
            block = %{"type" => "thinking", "thinking" => part.thinking.text}

            if part.thinking.signature do
              Map.put(block, "signature", part.thinking.signature)
            else
              block
            end

          :redacted_thinking ->
            %{"type" => "redacted_thinking", "data" => part.thinking.text}

          _ ->
            %{"type" => "text", "text" => inspect(part)}
        end
      end)

    %{"role" => "assistant", "content" => content}
  end

  defp translate_message(%Message{role: :user} = msg) do
    content =
      Enum.map(msg.content, fn part ->
        case part.kind do
          :text ->
            %{"type" => "text", "text" => part.text}

          :image ->
            translate_image(part.image)

          :document ->
            doc = part.document

            source =
              if doc[:data] do
                %{
                  "type" => "base64",
                  "media_type" => doc[:media_type] || "application/pdf",
                  "data" => Base.encode64(doc[:data])
                }
              else
                %{"type" => "url", "url" => doc[:url]}
              end

            %{"type" => "document", "source" => source}

          _ ->
            %{"type" => "text", "text" => inspect(part)}
        end
      end)

    %{"role" => "user", "content" => content}
  end

  defp translate_image(image) do
    source =
      if image[:data] do
        %{
          "type" => "base64",
          "media_type" => image[:media_type] || "image/png",
          "data" => Base.encode64(image[:data])
        }
      else
        %{"type" => "url", "url" => image[:url]}
      end

    %{"type" => "image", "source" => source}
  end

  defp to_string_content(content) when is_binary(content), do: content
  defp to_string_content(content) when is_map(content), do: Jason.encode!(content)
  defp to_string_content(content) when is_list(content), do: Jason.encode!(content)
  defp to_string_content(content), do: inspect(content)

  defp add_tools(body, %{tools: nil}), do: body
  defp add_tools(body, %{tools: []}), do: body

  defp add_tools(body, %{tools: tools}) do
    translated =
      Enum.map(tools, fn tool ->
        %{
          "name" => tool.name,
          "description" => tool.description,
          "input_schema" => tool.parameters
        }
      end)

    Map.put(body, "tools", translated)
  end

  defp add_tool_choice(body, %{tool_choice: nil}), do: body

  defp add_tool_choice(body, %{tool_choice: %{mode: :auto}}) do
    Map.put(body, "tool_choice", %{"type" => "auto"})
  end

  defp add_tool_choice(body, %{tool_choice: %{mode: :none}}) do
    # Anthropic: omit tools from request entirely for "none" mode
    Map.delete(body, "tools")
  end

  defp add_tool_choice(body, %{tool_choice: %{mode: :required}}) do
    Map.put(body, "tool_choice", %{"type" => "any"})
  end

  defp add_tool_choice(body, %{tool_choice: %{mode: :named, tool_name: name}}) do
    Map.put(body, "tool_choice", %{"type" => "tool", "name" => name})
  end

  defp add_response_format(body, %{response_format: nil}), do: body

  defp add_response_format(body, %{response_format: %{type: :json_schema, json_schema: schema}}) do
    # Anthropic doesn't have native json_schema mode.
    # We use tool-based extraction: define a tool with the schema and force the model to call it.
    tool = %{
      "name" => "_extract_json",
      "description" => "Extract structured output matching the required schema.",
      "input_schema" => schema
    }

    existing_tools = Map.get(body, "tools", [])
    body = Map.put(body, "tools", existing_tools ++ [tool])
    Map.put(body, "tool_choice", %{"type" => "tool", "name" => "_extract_json"})
  end

  defp add_response_format(body, _), do: body

  defp add_thinking(body, %Request{} = request) do
    provider_opts = get_in(request.provider_options || %{}, ["anthropic"]) || %{}

    case provider_opts["thinking"] do
      %{} = thinking -> Map.put(body, "thinking", thinking)
      _ -> body
    end
  end

  defp apply_provider_options(body, %Request{provider_options: nil}), do: body

  defp apply_provider_options(body, %Request{provider_options: opts}) do
    case Map.get(opts, "anthropic") do
      nil ->
        body

      anthropic_opts ->
        # Merge any additional body params (excluding our handled keys)
        handled_keys = ["beta_headers", "auto_cache", "thinking"]
        extra = Map.drop(anthropic_opts, handled_keys)
        Map.merge(body, extra)
    end
  end

  # --- Response Parsing ---

  defp parse_response(body, request, resp_headers) do
    content_parts = parse_content_blocks(body["content"] || [])

    message = %Message{
      role: :assistant,
      content: content_parts
    }

    usage = parse_usage(body["usage"])
    finish_reason = map_finish_reason(body["stop_reason"])
    rate_limit = parse_rate_limit(resp_headers)

    %Response{
      id: body["id"] || "",
      model: body["model"] || request.model,
      provider: name(),
      message: message,
      finish_reason: finish_reason,
      usage: usage,
      raw: body,
      rate_limit: rate_limit,
      warnings: []
    }
  end

  defp parse_content_blocks(blocks) do
    Enum.map(blocks, fn block ->
      case block["type"] do
        "text" ->
          ContentPart.text(block["text"])

        "tool_use" ->
          ContentPart.tool_call(
            block["id"],
            block["name"],
            block["input"] || %{}
          )

        "thinking" ->
          ContentPart.thinking(block["thinking"], block["signature"])

        "redacted_thinking" ->
          ContentPart.redacted_thinking(block["data"])

        _ ->
          ContentPart.text(inspect(block))
      end
    end)
  end

  defp parse_usage(nil), do: %Usage{}

  defp parse_usage(usage) do
    input = usage["input_tokens"] || 0
    output = usage["output_tokens"] || 0

    %Usage{
      input_tokens: input,
      output_tokens: output,
      total_tokens: input + output,
      cache_read_tokens: usage["cache_read_input_tokens"],
      cache_write_tokens: usage["cache_creation_input_tokens"],
      raw: usage
    }
  end

  defp map_finish_reason("end_turn"), do: FinishReason.new(:stop, "end_turn")
  defp map_finish_reason("stop_sequence"), do: FinishReason.new(:stop, "stop_sequence")
  defp map_finish_reason("max_tokens"), do: FinishReason.new(:length, "max_tokens")
  defp map_finish_reason("tool_use"), do: FinishReason.new(:tool_calls, "tool_use")
  defp map_finish_reason(other), do: FinishReason.new(:other, other)

  defp parse_rate_limit(headers) do
    get = fn name ->
      case get_header_value(headers, name) do
        nil ->
          nil

        val ->
          case Integer.parse(val) do
            {n, _} -> n
            :error -> nil
          end
      end
    end

    %RateLimitInfo{
      requests_remaining: get.("anthropic-ratelimit-requests-remaining"),
      requests_limit: get.("anthropic-ratelimit-requests-limit"),
      tokens_remaining: get.("anthropic-ratelimit-tokens-remaining"),
      tokens_limit: get.("anthropic-ratelimit-tokens-limit")
    }
  end

  defp get_header_value(headers, name) when is_map(headers) do
    case Map.get(headers, name) do
      [v | _] -> v
      v when is_binary(v) -> v
      _ -> nil
    end
  end

  defp get_header_value(headers, name) when is_list(headers) do
    Enum.find_value(headers, fn
      {^name, v} -> v
      _ -> nil
    end)
  end

  defp get_header_value(_, _), do: nil

  # --- Streaming Translation ---

  defp translate_sse_event({event_type, data}) do
    case Jason.decode(data) do
      {:ok, json} -> translate_anthropic_event(event_type, json)
      {:error, _} -> []
    end
  end

  defp translate_anthropic_event("message_start", json) do
    usage =
      if json["message"]["usage"] do
        parse_usage(json["message"]["usage"])
      else
        nil
      end

    [%StreamEvent{type: :stream_start, usage: usage}]
  end

  defp translate_anthropic_event("content_block_start", json) do
    block = json["content_block"] || %{}
    index = json["index"]
    text_id = "block_#{index}"

    case block["type"] do
      "text" ->
        [%StreamEvent{type: :text_start, text_id: text_id}]

      "tool_use" ->
        tc = %{
          id: block["id"],
          name: block["name"],
          arguments: %{},
          raw_arguments: ""
        }

        [%StreamEvent{type: :tool_call_start, tool_call: tc}]

      "thinking" ->
        [%StreamEvent{type: :reasoning_start}]

      _ ->
        []
    end
  end

  defp translate_anthropic_event("content_block_delta", json) do
    delta = json["delta"] || %{}
    index = json["index"]
    text_id = "block_#{index}"

    case delta["type"] do
      "text_delta" ->
        [%StreamEvent{type: :text_delta, delta: delta["text"], text_id: text_id}]

      "input_json_delta" ->
        tc = %{raw_arguments: delta["partial_json"] || ""}
        [%StreamEvent{type: :tool_call_delta, tool_call: tc}]

      "thinking_delta" ->
        [%StreamEvent{type: :reasoning_delta, reasoning_delta: delta["thinking"]}]

      _ ->
        []
    end
  end

  defp translate_anthropic_event("content_block_stop", json) do
    index = json["index"]
    text_id = "block_#{index}"

    # We don't know the block type here easily, so emit a generic end.
    # The accumulator handles this correctly regardless.
    [%StreamEvent{type: :text_end, text_id: text_id}]
  end

  defp translate_anthropic_event("message_delta", json) do
    delta = json["delta"] || %{}
    usage = if json["usage"], do: parse_usage(json["usage"]), else: nil
    finish_reason = map_finish_reason(delta["stop_reason"])

    [%StreamEvent{type: :finish, finish_reason: finish_reason, usage: usage}]
  end

  defp translate_anthropic_event("message_stop", _json), do: []

  defp translate_anthropic_event(_event_type, _json), do: []
end
