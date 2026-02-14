defmodule Attractor.LLM.Provider.Anthropic.CacheInjector do
  @moduledoc """
  Automatic cache_control breakpoint injection for Anthropic.

  Injects `cache_control: {"type": "ephemeral"}` on:
  1. The last system block
  2. The last tool definition
  3. The last user message content block
  """

  @cache_control %{"type" => "ephemeral"}

  @doc """
  Inject cache_control breakpoints into an Anthropic request body.
  """
  @spec inject(map()) :: map()
  def inject(body) do
    body
    |> inject_system_cache()
    |> inject_tool_cache()
    |> inject_last_user_cache()
  end

  # Inject cache_control on the last system block
  defp inject_system_cache(%{"system" => system} = body) when is_list(system) and system != [] do
    system = List.update_at(system, -1, &Map.put(&1, "cache_control", @cache_control))
    Map.put(body, "system", system)
  end

  defp inject_system_cache(%{"system" => system} = body) when is_binary(system) do
    Map.put(body, "system", [
      %{"type" => "text", "text" => system, "cache_control" => @cache_control}
    ])
  end

  defp inject_system_cache(body), do: body

  # Inject cache_control on the last tool definition
  defp inject_tool_cache(%{"tools" => tools} = body) when is_list(tools) and tools != [] do
    tools = List.update_at(tools, -1, &Map.put(&1, "cache_control", @cache_control))
    Map.put(body, "tools", tools)
  end

  defp inject_tool_cache(body), do: body

  # Inject cache_control on the last content block of the last user message
  defp inject_last_user_cache(%{"messages" => messages} = body) when is_list(messages) do
    last_user_idx =
      messages
      |> Enum.with_index()
      |> Enum.filter(fn {msg, _} -> msg["role"] == "user" end)
      |> List.last()

    case last_user_idx do
      nil ->
        body

      {msg, idx} ->
        content = msg["content"]

        updated_content =
          cond do
            is_list(content) and content != [] ->
              List.update_at(content, -1, &Map.put(&1, "cache_control", @cache_control))

            is_binary(content) ->
              [%{"type" => "text", "text" => content, "cache_control" => @cache_control}]

            true ->
              content
          end

        updated_msg = Map.put(msg, "content", updated_content)
        messages = List.replace_at(messages, idx, updated_msg)
        Map.put(body, "messages", messages)
    end
  end

  defp inject_last_user_cache(body), do: body
end
