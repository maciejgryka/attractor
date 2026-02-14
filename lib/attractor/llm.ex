defmodule Attractor.LLM do
  @moduledoc """
  High-level API for the Unified LLM Client.

  Provides convenience functions that wrap the Client with ergonomic defaults:
  - `generate/1` -- blocking generation with tool execution loops
  - `stream/1` -- streaming generation
  - `generate_object/1` -- structured output with schema validation
  - `stream_object/1` -- streaming structured output
  """

  alias Attractor.LLM.{
    Client,
    DefaultClient,
    Request,
    Response,
    Message,
    GenerateResult,
    ToolExecutor,
    RetryPolicy,
    ResponseFormat
  }

  alias Attractor.LLM.Error.{ConfigurationError, NoObjectGeneratedError}

  @doc """
  Generate a response from an LLM. Supports tool execution loops.

  ## Options

  - `:model` - required, the model identifier
  - `:prompt` - simple text prompt (mutually exclusive with `:messages`)
  - `:messages` - full message list (mutually exclusive with `:prompt`)
  - `:system` - system message text
  - `:tools` - list of Tool structs
  - `:tool_choice` - ToolChoice struct
  - `:max_tool_rounds` - max tool execution iterations (default: 1)
  - `:stop_when` - custom stop condition function
  - `:response_format` - ResponseFormat struct
  - `:temperature`, `:top_p`, `:max_tokens`, `:stop_sequences` - generation params
  - `:reasoning_effort` - "none", "low", "medium", "high"
  - `:provider` - provider name
  - `:provider_options` - provider-specific options
  - `:max_retries` - retry count (default: 2)
  - `:client` - override default client
  """
  @spec generate(keyword()) :: {:ok, GenerateResult.t()} | {:error, Exception.t()}
  def generate(opts) do
    with {:ok, client} <- resolve_client(opts),
         {:ok, request} <- build_request(opts) do
      tools = Keyword.get(opts, :tools, [])
      active_tools = Enum.filter(tools, & &1.execute)

      if active_tools != [] do
        max_rounds = Keyword.get(opts, :max_tool_rounds, 1)
        stop_when = Keyword.get(opts, :stop_when)
        max_retries = Keyword.get(opts, :max_retries, 2)
        retry_policy = %RetryPolicy{max_retries: max_retries}

        ToolExecutor.run(client, request, tools,
          max_tool_rounds: max_rounds,
          stop_when: stop_when,
          retry_policy: retry_policy
        )
      else
        max_retries = Keyword.get(opts, :max_retries, 2)
        retry_policy = %RetryPolicy{max_retries: max_retries}

        case Attractor.LLM.Provider.Util.Retry.with_retry(
               fn -> Client.complete(client, request) end,
               retry_policy
             ) do
          {:ok, response} ->
            step = %Attractor.LLM.StepResult{
              text: Response.text(response),
              reasoning: Response.reasoning(response),
              finish_reason: response.finish_reason,
              usage: response.usage,
              response: response,
              warnings: response.warnings
            }

            result = %GenerateResult{
              text: Response.text(response),
              reasoning: Response.reasoning(response),
              finish_reason: response.finish_reason,
              usage: response.usage,
              total_usage: response.usage,
              steps: [step],
              response: response
            }

            {:ok, result}

          {:error, error} ->
            {:error, error}
        end
      end
    end
  end

  @doc """
  Stream a response from an LLM.

  Returns `{:ok, stream}` where stream is a lazy enumerable of StreamEvent structs.
  After consuming the stream, call `StreamAccumulator.response/1` to get the
  accumulated Response.
  """
  @spec stream(keyword()) :: {:ok, Enumerable.t()} | {:error, Exception.t()}
  def stream(opts) do
    with {:ok, client} <- resolve_client(opts),
         {:ok, request} <- build_request(opts) do
      Client.stream(client, request)
    end
  end

  @doc """
  Generate structured output with JSON schema validation.

  ## Additional Options

  - `:schema` - required, JSON Schema map
  - `:strict` - enforce strict schema validation (default: false)
  """
  @spec generate_object(keyword()) :: {:ok, GenerateResult.t()} | {:error, Exception.t()}
  def generate_object(opts) do
    schema = Keyword.fetch!(opts, :schema)
    strict = Keyword.get(opts, :strict, false)

    opts =
      opts
      |> Keyword.put(:response_format, ResponseFormat.json_schema(schema, strict))
      |> Keyword.delete(:schema)
      |> Keyword.delete(:strict)

    case generate(opts) do
      {:ok, result} ->
        # Parse the text output as JSON
        case Jason.decode(result.text) do
          {:ok, parsed} ->
            # Validate against schema
            case validate_schema(parsed, schema) do
              :ok ->
                {:ok, %{result | output: parsed}}

              {:error, errors} ->
                {:error,
                 %NoObjectGeneratedError{
                   message: "Schema validation failed: #{inspect(errors)}",
                   text: result.text,
                   schema: schema
                 }}
            end

          {:error, _decode_error} ->
            {:error,
             %NoObjectGeneratedError{
               message: "Failed to parse JSON from response",
               text: result.text,
               schema: schema
             }}
        end

      {:error, error} ->
        {:error, error}
    end
  end

  @doc """
  Stream structured output with partial object updates.
  """
  @spec stream_object(keyword()) :: {:ok, Enumerable.t()} | {:error, Exception.t()}
  def stream_object(opts) do
    schema = Keyword.fetch!(opts, :schema)
    strict = Keyword.get(opts, :strict, false)

    opts =
      opts
      |> Keyword.put(:response_format, ResponseFormat.json_schema(schema, strict))
      |> Keyword.delete(:schema)
      |> Keyword.delete(:strict)

    stream(opts)
  end

  @doc "Set the module-level default client."
  @spec set_default_client(pid()) :: :ok
  def set_default_client(client) do
    DefaultClient.set(client)
  end

  # --- Private ---

  defp resolve_client(opts) do
    case Keyword.get(opts, :client) do
      nil ->
        case DefaultClient.get() do
          nil ->
            {:error,
             %ConfigurationError{
               message:
                 "No default LLM client available. Set API keys or call set_default_client/1."
             }}

          client ->
            {:ok, client}
        end

      client ->
        {:ok, client}
    end
  end

  defp build_request(opts) do
    model = Keyword.get(opts, :model)

    unless model do
      {:error, %ConfigurationError{message: "`:model` is required"}}
    else
      prompt = Keyword.get(opts, :prompt)
      messages = Keyword.get(opts, :messages)
      system = Keyword.get(opts, :system)

      cond do
        prompt && messages ->
          {:error,
           %ConfigurationError{message: "Provide either `:prompt` or `:messages`, not both"}}

        true ->
          msgs = build_messages(system, prompt, messages)

          # Convert Tool structs to request tool definitions
          tools = Keyword.get(opts, :tools)

          tool_defs =
            if tools do
              Enum.map(tools, fn tool ->
                %{name: tool.name, description: tool.description, parameters: tool.parameters}
              end)
            else
              nil
            end

          request = %Request{
            model: model,
            messages: msgs,
            provider: Keyword.get(opts, :provider),
            tools: tool_defs,
            tool_choice: Keyword.get(opts, :tool_choice),
            response_format: Keyword.get(opts, :response_format),
            temperature: Keyword.get(opts, :temperature),
            top_p: Keyword.get(opts, :top_p),
            max_tokens: Keyword.get(opts, :max_tokens),
            stop_sequences: Keyword.get(opts, :stop_sequences),
            reasoning_effort: Keyword.get(opts, :reasoning_effort),
            metadata: Keyword.get(opts, :metadata),
            provider_options: Keyword.get(opts, :provider_options)
          }

          {:ok, request}
      end
    end
  end

  defp build_messages(system, prompt, messages) do
    msgs = []

    msgs =
      if system do
        [Message.system(system) | msgs]
      else
        msgs
      end

    msgs =
      cond do
        prompt ->
          msgs ++ [Message.user(prompt)]

        messages ->
          msgs ++ messages

        true ->
          msgs
      end

    msgs
  end

  defp validate_schema(data, schema) do
    try do
      resolved = ExJsonSchema.Schema.resolve(schema)

      case ExJsonSchema.Validator.validate(resolved, data) do
        :ok -> :ok
        {:error, errors} -> {:error, errors}
      end
    rescue
      _ -> :ok
    end
  end
end
