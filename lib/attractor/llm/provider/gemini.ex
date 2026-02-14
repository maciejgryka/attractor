defmodule Attractor.LLM.Provider.Gemini do
  @moduledoc """
  Gemini native API adapter (`/v1beta/models/*/generateContent`).

  Uses the native Gemini API (NOT OpenAI-compatible endpoints) for proper
  grounding, code execution, and system instruction support.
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

  @default_base_url "https://generativelanguage.googleapis.com"

  @type config :: %{
          :api_key => String.t(),
          optional(:base_url) => String.t(),
          optional(:default_headers) => map(),
          optional(:timeout) => non_neg_integer()
        }

  @impl true
  def name, do: "gemini"

  @impl true
  def complete(config, %Request{} = request) do
    url = build_url(config, request.model, "generateContent")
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
    # Gemini supports SSE via ?alt=sse query parameter
    url = build_url(config, request.model, "streamGenerateContent") <> "&alt=sse"
    body = build_request_body(request)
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

  defp build_url(config, model, action) do
    base = config[:base_url] || @default_base_url
    base = String.trim_trailing(base, "/")
    "#{base}/v1beta/models/#{model}:#{action}?key=#{config.api_key}"
  end

  defp build_headers(config) do
    headers = %{"content-type" => "application/json"}
    Map.merge(headers, config[:default_headers] || %{})
  end

  defp build_request_body(%Request{} = request) do
    {system_instruction, contents} = extract_system_and_contents(request.messages)

    body = %{"contents" => contents}

    body =
      if system_instruction do
        Map.put(body, "systemInstruction", %{"parts" => [%{"text" => system_instruction}]})
      else
        body
      end

    body = add_generation_config(body, request)
    body = add_tools(body, request)
    body = add_tool_config(body, request)
    body = add_safety_settings(body, request)
    body = apply_provider_options(body, request)

    body
  end

  defp extract_system_and_contents(messages) do
    {system_msgs, other_msgs} =
      Enum.split_with(messages, fn msg -> msg.role in [:system, :developer] end)

    system_text =
      system_msgs
      |> Enum.flat_map(fn msg ->
        msg.content
        |> Enum.filter(&(&1.kind == :text))
        |> Enum.map(& &1.text)
      end)
      |> Enum.join("\n\n")

    system_instruction = if system_text != "", do: system_text, else: nil

    contents =
      other_msgs
      |> merge_tool_messages()
      |> Enum.map(&translate_message/1)

    {system_instruction, contents}
  end

  # Gemini expects tool results in "user" role messages.
  # Merge consecutive tool messages into the preceding or following user message.
  defp merge_tool_messages(messages) do
    messages
    |> Enum.reduce([], fn msg, acc ->
      case {msg.role, acc} do
        # Tool messages become user messages
        {:tool, _} ->
          [%{msg | role: :user} | acc]

        # Merge consecutive user messages
        {:user, [%{role: :user} = prev | rest]} ->
          [%{prev | content: prev.content ++ msg.content} | rest]

        _ ->
          [msg | acc]
      end
    end)
    |> Enum.reverse()
  end

  defp translate_message(%Message{role: role} = msg) do
    gemini_role =
      case role do
        :assistant -> "model"
        :user -> "user"
        _ -> "user"
      end

    parts = Enum.flat_map(msg.content, &translate_part/1)
    %{"role" => gemini_role, "parts" => parts}
  end

  defp translate_part(%ContentPart{kind: :text} = part) do
    [%{"text" => part.text}]
  end

  defp translate_part(%ContentPart{kind: :image} = part) do
    image = part.image

    if image[:data] do
      [
        %{
          "inlineData" => %{
            "mimeType" => image[:media_type] || "image/png",
            "data" => Base.encode64(image[:data])
          }
        }
      ]
    else
      [
        %{
          "fileData" => %{
            "mimeType" => image[:media_type] || "image/jpeg",
            "fileUri" => image[:url]
          }
        }
      ]
    end
  end

  defp translate_part(%ContentPart{kind: :tool_call} = part) do
    tc = part.tool_call
    args = if is_binary(tc.arguments), do: Jason.decode!(tc.arguments), else: tc.arguments
    [%{"functionCall" => %{"name" => tc.name, "args" => args}}]
  end

  defp translate_part(%ContentPart{kind: :tool_result} = part) do
    tr = part.tool_result
    content = if is_binary(tr.content), do: %{"result" => tr.content}, else: tr.content

    # Look up function name from the tool_call_id
    # In Gemini, functionResponse uses the function name, not call ID
    # We store name in the tool_call_id field as "name:id" for Gemini
    name = extract_function_name(tr.tool_call_id)

    [%{"functionResponse" => %{"name" => name, "response" => content}}]
  end

  defp translate_part(%ContentPart{kind: :thinking} = part) do
    [%{"text" => "[Thinking: #{part.thinking.text}]"}]
  end

  defp translate_part(_part), do: []

  defp extract_function_name(tool_call_id) do
    # If the ID contains a colon, the part before it is the function name
    case String.split(tool_call_id, ":", parts: 2) do
      [name, _id] -> name
      [id] -> id
    end
  end

  defp add_generation_config(body, request) do
    config = %{}

    config =
      if request.temperature,
        do: Map.put(config, "temperature", request.temperature),
        else: config

    config = if request.top_p, do: Map.put(config, "topP", request.top_p), else: config

    config =
      if request.max_tokens,
        do: Map.put(config, "maxOutputTokens", request.max_tokens),
        else: config

    config =
      if request.stop_sequences,
        do: Map.put(config, "stopSequences", request.stop_sequences),
        else: config

    config = add_response_format_to_config(config, request)
    config = add_thinking_config(config, request)

    if config == %{}, do: body, else: Map.put(body, "generationConfig", config)
  end

  defp add_response_format_to_config(config, %{response_format: nil}), do: config

  defp add_response_format_to_config(config, %{response_format: %{type: :json}}) do
    Map.put(config, "responseMimeType", "application/json")
  end

  defp add_response_format_to_config(config, %{
         response_format: %{type: :json_schema, json_schema: schema}
       }) do
    config
    |> Map.put("responseMimeType", "application/json")
    |> Map.put("responseSchema", schema)
  end

  defp add_response_format_to_config(config, _), do: config

  defp add_thinking_config(config, request) do
    provider_opts = get_in(request.provider_options || %{}, ["gemini"]) || %{}

    case provider_opts["thinking_config"] do
      %{} = thinking -> Map.put(config, "thinkingConfig", thinking)
      _ -> config
    end
  end

  defp add_tools(body, %{tools: nil}), do: body
  defp add_tools(body, %{tools: []}), do: body

  defp add_tools(body, %{tools: tools}) do
    declarations =
      Enum.map(tools, fn tool ->
        %{
          "name" => tool.name,
          "description" => tool.description,
          "parameters" => tool.parameters
        }
      end)

    Map.put(body, "tools", [%{"functionDeclarations" => declarations}])
  end

  defp add_tool_config(body, %{tool_choice: nil}), do: body

  defp add_tool_config(body, %{tool_choice: %{mode: :auto}}) do
    Map.put(body, "toolConfig", %{"functionCallingConfig" => %{"mode" => "AUTO"}})
  end

  defp add_tool_config(body, %{tool_choice: %{mode: :none}}) do
    Map.put(body, "toolConfig", %{"functionCallingConfig" => %{"mode" => "NONE"}})
  end

  defp add_tool_config(body, %{tool_choice: %{mode: :required}}) do
    Map.put(body, "toolConfig", %{"functionCallingConfig" => %{"mode" => "ANY"}})
  end

  defp add_tool_config(body, %{tool_choice: %{mode: :named, tool_name: name}}) do
    Map.put(body, "toolConfig", %{
      "functionCallingConfig" => %{
        "mode" => "ANY",
        "allowedFunctionNames" => [name]
      }
    })
  end

  defp add_safety_settings(body, request) do
    provider_opts = get_in(request.provider_options || %{}, ["gemini"]) || %{}

    case provider_opts["safety_settings"] do
      settings when is_list(settings) -> Map.put(body, "safetySettings", settings)
      _ -> body
    end
  end

  defp apply_provider_options(body, %Request{provider_options: nil}), do: body

  defp apply_provider_options(body, %Request{provider_options: opts}) do
    case Map.get(opts, "gemini") do
      nil ->
        body

      gemini_opts ->
        handled_keys = ["thinking_config", "safety_settings"]
        extra = Map.drop(gemini_opts, handled_keys)
        Map.merge(body, extra)
    end
  end

  # --- Response Parsing ---

  defp parse_response(body, request, _resp_headers) do
    candidate = List.first(body["candidates"] || []) || %{}
    content = candidate["content"] || %{}
    parts = content["parts"] || []

    content_parts = parse_parts(parts)

    message = %Message{
      role: :assistant,
      content: content_parts
    }

    usage = parse_usage(body["usageMetadata"])
    finish_reason = map_finish_reason(candidate["finishReason"], content_parts)

    %Response{
      id: body["id"] || generate_id(),
      model: body["modelVersion"] || request.model,
      provider: name(),
      message: message,
      finish_reason: finish_reason,
      usage: usage,
      raw: body,
      warnings: []
    }
  end

  defp parse_parts(parts) do
    Enum.flat_map(parts, fn part ->
      cond do
        part["text"] ->
          [ContentPart.text(part["text"])]

        part["functionCall"] ->
          fc = part["functionCall"]
          # Gemini doesn't assign unique IDs, generate synthetic ones
          id = "#{fc["name"]}:call_#{:crypto.strong_rand_bytes(8) |> Base.encode16(case: :lower)}"
          [ContentPart.tool_call(id, fc["name"], fc["args"] || %{})]

        part["thought"] ->
          [ContentPart.thinking(part["thought"])]

        true ->
          []
      end
    end)
  end

  defp parse_usage(nil), do: %Usage{}

  defp parse_usage(metadata) do
    input = metadata["promptTokenCount"] || 0
    output = metadata["candidatesTokenCount"] || 0

    %Usage{
      input_tokens: input,
      output_tokens: output,
      total_tokens: input + output,
      reasoning_tokens: metadata["thoughtsTokenCount"],
      cache_read_tokens: metadata["cachedContentTokenCount"],
      raw: metadata
    }
  end

  defp map_finish_reason("STOP", _parts), do: FinishReason.new(:stop, "STOP")
  defp map_finish_reason("MAX_TOKENS", _parts), do: FinishReason.new(:length, "MAX_TOKENS")
  defp map_finish_reason("SAFETY", _parts), do: FinishReason.new(:content_filter, "SAFETY")

  defp map_finish_reason("RECITATION", _parts),
    do: FinishReason.new(:content_filter, "RECITATION")

  defp map_finish_reason(_reason, parts) do
    # Gemini doesn't have a dedicated tool_calls finish reason.
    # Infer from the presence of functionCall parts.
    has_tool_calls = Enum.any?(parts, &(&1.kind == :tool_call))

    if has_tool_calls do
      FinishReason.new(:tool_calls, "inferred_from_parts")
    else
      FinishReason.new(:stop, nil)
    end
  end

  defp generate_id do
    "gemini_" <> (:crypto.strong_rand_bytes(12) |> Base.encode16(case: :lower))
  end

  # --- Streaming Translation ---

  defp translate_sse_event({_event_type, data}) do
    case Jason.decode(data) do
      {:ok, json} -> translate_gemini_chunk(json)
      {:error, _} -> []
    end
  end

  defp translate_gemini_chunk(json) do
    candidate = List.first(json["candidates"] || []) || %{}
    content = candidate["content"] || %{}
    parts = content["parts"] || []
    usage_meta = json["usageMetadata"]

    events =
      Enum.flat_map(parts, fn part ->
        cond do
          part["text"] ->
            [%StreamEvent{type: :text_delta, delta: part["text"]}]

          part["functionCall"] ->
            fc = part["functionCall"]

            id =
              "#{fc["name"]}:call_#{:crypto.strong_rand_bytes(8) |> Base.encode16(case: :lower)}"

            args =
              case Jason.decode(Jason.encode!(fc["args"] || %{})) do
                {:ok, parsed} -> parsed
                _ -> %{}
              end

            tc = %{id: id, name: fc["name"], arguments: args}

            [
              %StreamEvent{type: :tool_call_start, tool_call: tc},
              %StreamEvent{type: :tool_call_end, tool_call: tc}
            ]

          part["thought"] ->
            [%StreamEvent{type: :reasoning_delta, reasoning_delta: part["thought"]}]

          true ->
            []
        end
      end)

    # Add finish event if this is the last chunk
    finish_events =
      if candidate["finishReason"] do
        usage = if usage_meta, do: parse_usage(usage_meta), else: nil
        finish_reason = map_finish_reason(candidate["finishReason"], [])
        [%StreamEvent{type: :finish, finish_reason: finish_reason, usage: usage}]
      else
        []
      end

    events ++ finish_events
  end
end
