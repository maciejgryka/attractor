defmodule Attractor.Agent.Profile.Behaviour do
  @moduledoc """
  Behaviour for provider-specific profiles.

  Each profile defines the tool set, system prompt, and configuration
  aligned with a specific LLM provider's native agent tooling.
  """

  alias Attractor.Agent.Tool.{Registry, Definition}

  @type t :: %{
          __struct__: atom(),
          id: String.t(),
          model: String.t(),
          tool_registry: Registry.t()
        }

  @callback id(profile :: term()) :: String.t()
  @callback model(profile :: term()) :: String.t()
  @callback tool_registry(profile :: term()) :: Registry.t()
  @callback build_system_prompt(
              profile :: term(),
              environment :: map(),
              project_docs :: String.t()
            ) :: String.t()
  @callback tools(profile :: term()) :: [Definition.t()]
  @callback provider_options(profile :: term()) :: map() | nil
  @callback supports_reasoning?(profile :: term()) :: boolean()
  @callback supports_streaming?(profile :: term()) :: boolean()
  @callback supports_parallel_tool_calls?(profile :: term()) :: boolean()
  @callback context_window_size(profile :: term()) :: non_neg_integer()
  @callback default_command_timeout_ms(profile :: term()) :: non_neg_integer()
  @callback project_doc_patterns(profile :: term()) :: [String.t()]
end
