defmodule Attractor.LLM.Provider.OpenAI do
  @moduledoc """
  OpenAI Responses API adapter (`/v1/responses`).

  Uses the native Responses API (NOT Chat Completions) for proper
  reasoning token support and server-side conversation state.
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

  alias Attractor.LLM.Provider.Util.{HTTP, SSE}
  alias Attractor.LLM.Error.Classifier

  @default_base_url "https://api.openai.com"

  @type config :: %{
          :api_key => String.t(),
          optional(:base_url) => String.t(),
          optional(:org_id) => String.t(),
          optional(:project_id) => String.t(),
          optional(:default_headers) => map(),
          optional(:timeout) => non_neg_integer()
        }

  @impl true
  def name, do: "openai"

  @impl true
  def complete(config, %Request{} = request) do
    url = build_url(config, "/v1/responses")
    body = build_request_body(request)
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
    url = build_url(config, "/v1/responses")
    body = build_request_body(request) |> Map.put("stream", true)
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

  defp build_headers(config, _request) do
    headers = %{
      "authorization" => "Bearer #{config.api_key}",
      "content-type" => "application/json"
    }

    headers =
      if config[:org_id],
        do: Map.put(headers, "openai-organization", config[:org_id]),
        else: headers

    headers =
      if config[:project_id],
        do: Map.put(headers, "openai-project", config[:project_id]),
        else: headers

    Map.merge(headers, config[:default_headers] || %{})
  end

  defp build_request_body(%Request{} = request) do
    {instructions, input_items} = extract_system_and_input(request.messages)

    body = %{
      "model" => request.model,
      "input" => input_items
    }

    body = if instructions != "", do: Map.put(body, "instructions", instructions), else: body

    body =
      if request.max_tokens,
        do: Map.put(body, "max_output_tokens", request.max_tokens),
        else: body

    body =
      if request.temperature, do: Map.put(body, "temperature", request.temperature), else: body

    body = if request.top_p, do: Map.put(body, "top_p", request.top_p), else: body

    body =
      if request.stop_sequences do
        Map.put(body, "stop", request.stop_sequences)
      else
        body
      end

    body = add_reasoning(body, request)
    body = add_tools(body, request)
    body = add_tool_choice(body, request)
    body = add_response_format(body, request)
    body = apply_provider_options(body, request)

    body
  end

  defp extract_system_and_input(messages) do
    {system_msgs, other_msgs} =
      Enum.split_with(messages, fn msg -> msg.role in [:system, :developer] end)

    instructions =
      system_msgs
      |> Enum.flat_map(fn msg ->
        msg.content
        |> Enum.filter(&(&1.kind == :text))
        |> Enum.map(& &1.text)
      end)
      |> Enum.join("\n\n")

    input_items =
      Enum.flat_map(other_msgs, fn msg ->
        translate_message(msg)
      end)

    {instructions, input_items}
  end

  defp translate_message(%Message{role: :user} = msg) do
    content =
      Enum.map(msg.content, fn part ->
        case part.kind do
          :text -> %{"type" => "input_text", "text" => part.text}
          :image -> translate_image(part.image)
          _ -> %{"type" => "input_text", "text" => inspect(part)}
        end
      end)

    [%{"type" => "message", "role" => "user", "content" => content}]
  end

  defp translate_message(%Message{role: :assistant} = msg) do
    items = []

    # Responses API: text and tool calls are separate output items
    text_parts = Enum.filter(msg.content, &(&1.kind == :text))
    tool_call_parts = Enum.filter(msg.content, &(&1.kind == :tool_call))

    text_content =
      Enum.map(text_parts, fn part ->
        %{"type" => "output_text", "text" => part.text}
      end)

    items =
      if text_content != [] do
        items ++ [%{"type" => "message", "role" => "assistant", "content" => text_content}]
      else
        items
      end

    # Tool calls are top-level function_call items
    tool_items =
      Enum.map(tool_call_parts, fn part ->
        tc = part.tool_call
        args = if is_map(tc.arguments), do: Jason.encode!(tc.arguments), else: tc.arguments

        %{
          "type" => "function_call",
          "id" => tc.id,
          "name" => tc.name,
          "arguments" => args
        }
      end)

    items ++ tool_items
  end

  defp translate_message(%Message{role: :tool} = msg) do
    # Tool results are top-level function_call_output items
    Enum.map(msg.content, fn part ->
      case part.kind do
        :tool_result ->
          content = to_string_content(part.tool_result.content)

          %{
            "type" => "function_call_output",
            "call_id" => part.tool_result.tool_call_id,
            "output" => content
          }

        _ ->
          %{
            "type" => "function_call_output",
            "call_id" => msg.tool_call_id || "",
            "output" => part.text || ""
          }
      end
    end)
  end

  defp translate_message(_msg), do: []

  defp translate_image(image) do
    url =
      if image[:data] do
        media_type = image[:media_type] || "image/png"
        "data:#{media_type};base64,#{Base.encode64(image[:data])}"
      else
        image[:url]
      end

    item = %{"type" => "input_image", "image_url" => url}

    if image[:detail] do
      Map.put(item, "detail", image[:detail])
    else
      item
    end
  end

  defp to_string_content(content) when is_binary(content), do: content
  defp to_string_content(content), do: Jason.encode!(content)

  defp add_reasoning(body, %{reasoning_effort: nil}), do: body

  defp add_reasoning(body, %{reasoning_effort: effort}) do
    Map.put(body, "reasoning", %{"effort" => effort})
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

    # Merge with existing tools (e.g., web_search from provider_options)
    existing = Map.get(body, "tools", [])
    Map.put(body, "tools", existing ++ translated)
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

  defp add_response_format(body, %{
         response_format: %{type: :json_schema, json_schema: schema, strict: strict}
       }) do
    Map.put(body, "text", %{
      "format" => %{
        "type" => "json_schema",
        "json_schema" => %{
          "name" => "response",
          "schema" => schema,
          "strict" => strict
        }
      }
    })
  end

  defp add_response_format(body, %{response_format: %{type: :json}}) do
    Map.put(body, "text", %{"format" => %{"type" => "json_object"}})
  end

  defp add_response_format(body, _), do: body

  defp apply_provider_options(body, %Request{provider_options: nil}), do: body

  defp apply_provider_options(body, %Request{provider_options: opts}) do
    case Map.get(opts, "openai") do
      nil -> body
      openai_opts -> Map.merge(body, openai_opts)
    end
  end

  # --- Response Parsing ---

  defp parse_response(body, request, resp_headers) do
    content_parts = parse_output(body["output"] || [])

    message = %Message{
      role: :assistant,
      content: content_parts
    }

    usage = parse_usage(body["usage"])
    finish_reason = map_finish_reason(body["status"])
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

  defp parse_output(output_items) do
    Enum.flat_map(output_items, fn item ->
      case item["type"] do
        "message" ->
          Enum.map(item["content"] || [], fn content ->
            case content["type"] do
              "output_text" -> ContentPart.text(content["text"])
              _ -> ContentPart.text(inspect(content))
            end
          end)

        "function_call" ->
          args =
            case Jason.decode(item["arguments"] || "{}") do
              {:ok, parsed} -> parsed
              {:error, _} -> %{}
            end

          [ContentPart.tool_call(item["id"], item["name"], args)]

        _ ->
          []
      end
    end)
  end

  defp parse_usage(nil), do: %Usage{}

  defp parse_usage(usage) do
    input = usage["input_tokens"] || usage["prompt_tokens"] || 0
    output = usage["output_tokens"] || usage["completion_tokens"] || 0

    reasoning =
      get_in(usage, ["output_tokens_details", "reasoning_tokens"]) ||
        get_in(usage, ["completion_tokens_details", "reasoning_tokens"])

    cache_read =
      get_in(usage, ["input_tokens_details", "cached_tokens"]) ||
        get_in(usage, ["prompt_tokens_details", "cached_tokens"])

    %Usage{
      input_tokens: input,
      output_tokens: output,
      total_tokens: input + output,
      reasoning_tokens: reasoning,
      cache_read_tokens: cache_read,
      raw: usage
    }
  end

  defp map_finish_reason("completed"), do: FinishReason.new(:stop, "completed")
  defp map_finish_reason("stop"), do: FinishReason.new(:stop, "stop")
  defp map_finish_reason("length"), do: FinishReason.new(:length, "length")
  defp map_finish_reason("tool_calls"), do: FinishReason.new(:tool_calls, "tool_calls")

  defp map_finish_reason("content_filter"),
    do: FinishReason.new(:content_filter, "content_filter")

  defp map_finish_reason("incomplete"), do: FinishReason.new(:length, "incomplete")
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
      requests_remaining: get.("x-ratelimit-remaining-requests"),
      requests_limit: get.("x-ratelimit-limit-requests"),
      tokens_remaining: get.("x-ratelimit-remaining-tokens"),
      tokens_limit: get.("x-ratelimit-limit-tokens")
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
      {:ok, json} ->
        translate_openai_event(event_type, json)

      {:error, _} ->
        if data == "[DONE]" do
          []
        else
          []
        end
    end
  end

  defp translate_openai_event("response.created", _json) do
    [%StreamEvent{type: :stream_start}]
  end

  defp translate_openai_event("response.output_text.delta", json) do
    [%StreamEvent{type: :text_delta, delta: json["delta"], text_id: json["output_index"]}]
  end

  defp translate_openai_event("response.content_part.added", json) do
    text_id = "#{json["output_index"]}_#{json["content_index"]}"
    [%StreamEvent{type: :text_start, text_id: text_id}]
  end

  defp translate_openai_event("response.content_part.done", json) do
    text_id = "#{json["output_index"]}_#{json["content_index"]}"
    [%StreamEvent{type: :text_end, text_id: text_id}]
  end

  defp translate_openai_event("response.function_call_arguments.delta", json) do
    tc = %{id: json["item_id"], raw_arguments: json["delta"]}
    [%StreamEvent{type: :tool_call_delta, tool_call: tc}]
  end

  defp translate_openai_event("response.function_call_arguments.done", json) do
    args =
      case Jason.decode(json["arguments"] || "{}") do
        {:ok, parsed} -> parsed
        {:error, _} -> %{}
      end

    tc = %{
      id: json["item_id"],
      name: json["name"],
      arguments: args,
      raw_arguments: json["arguments"]
    }

    [%StreamEvent{type: :tool_call_end, tool_call: tc}]
  end

  defp translate_openai_event("response.output_item.added", json) do
    item = json["item"] || %{}

    case item["type"] do
      "function_call" ->
        tc = %{
          id: item["id"],
          name: item["name"],
          arguments: %{},
          raw_arguments: ""
        }

        [%StreamEvent{type: :tool_call_start, tool_call: tc}]

      _ ->
        []
    end
  end

  defp translate_openai_event("response.completed", json) do
    response = json["response"] || %{}
    usage = parse_usage(response["usage"])
    finish_reason = map_finish_reason(response["status"])

    [%StreamEvent{type: :finish, finish_reason: finish_reason, usage: usage}]
  end

  defp translate_openai_event(_event_type, _json), do: []
end
