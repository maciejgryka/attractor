defmodule Attractor.LLM.Message do
  @moduledoc """
  The fundamental unit of conversation. A conversation is an ordered list of Messages.
  """

  alias Attractor.LLM.ContentPart

  @type role :: :system | :user | :assistant | :tool | :developer

  @type t :: %__MODULE__{
          role: role(),
          content: [ContentPart.t()],
          name: String.t() | nil,
          tool_call_id: String.t() | nil
        }

  @enforce_keys [:role, :content]
  defstruct [:role, :content, :name, :tool_call_id]

  @doc "Create a system message."
  @spec system(String.t()) :: t()
  def system(text) do
    %__MODULE__{role: :system, content: [ContentPart.text(text)]}
  end

  @doc "Create a user message."
  @spec user(String.t()) :: t()
  def user(text) do
    %__MODULE__{role: :user, content: [ContentPart.text(text)]}
  end

  @doc "Create an assistant message."
  @spec assistant(String.t()) :: t()
  def assistant(text) do
    %__MODULE__{role: :assistant, content: [ContentPart.text(text)]}
  end

  @doc "Create a tool result message."
  @spec tool_result(String.t(), String.t() | map(), boolean()) :: t()
  def tool_result(tool_call_id, content, is_error \\ false) do
    %__MODULE__{
      role: :tool,
      content: [ContentPart.tool_result(tool_call_id, content, is_error)],
      tool_call_id: tool_call_id
    }
  end

  @doc "Concatenate text from all text content parts."
  @spec text(t()) :: String.t()
  def text(%__MODULE__{content: content}) do
    content
    |> Enum.filter(&(&1.kind == :text))
    |> Enum.map_join("", & &1.text)
  end
end
