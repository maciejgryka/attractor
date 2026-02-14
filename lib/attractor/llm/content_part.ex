defmodule Attractor.LLM.ContentPart do
  @moduledoc """
  Tagged-union content part. The `kind` field determines which data field is populated.
  """

  @type content_kind ::
          :text
          | :image
          | :audio
          | :document
          | :tool_call
          | :tool_result
          | :thinking
          | :redacted_thinking
          | String.t()

  @type t :: %__MODULE__{
          kind: content_kind(),
          text: String.t() | nil,
          image: image_data() | nil,
          audio: audio_data() | nil,
          document: document_data() | nil,
          tool_call: tool_call_data() | nil,
          tool_result: tool_result_data() | nil,
          thinking: thinking_data() | nil
        }

  @type image_data :: %{
          optional(:url) => String.t() | nil,
          optional(:data) => binary() | nil,
          optional(:media_type) => String.t() | nil,
          optional(:detail) => String.t() | nil
        }

  @type audio_data :: %{
          optional(:url) => String.t() | nil,
          optional(:data) => binary() | nil,
          optional(:media_type) => String.t() | nil
        }

  @type document_data :: %{
          optional(:url) => String.t() | nil,
          optional(:data) => binary() | nil,
          optional(:media_type) => String.t() | nil,
          optional(:file_name) => String.t() | nil
        }

  @type tool_call_data :: %{
          required(:id) => String.t(),
          required(:name) => String.t(),
          required(:arguments) => map() | String.t(),
          optional(:type) => String.t()
        }

  @type tool_result_data :: %{
          required(:tool_call_id) => String.t(),
          required(:content) => String.t() | map(),
          required(:is_error) => boolean(),
          optional(:image_data) => binary() | nil,
          optional(:image_media_type) => String.t() | nil
        }

  @type thinking_data :: %{
          required(:text) => String.t(),
          optional(:signature) => String.t() | nil,
          optional(:redacted) => boolean()
        }

  @enforce_keys [:kind]
  defstruct [:kind, :text, :image, :audio, :document, :tool_call, :tool_result, :thinking]

  @doc "Create a text content part."
  @spec text(String.t()) :: t()
  def text(text) do
    %__MODULE__{kind: :text, text: text}
  end

  @doc "Create an image content part from a URL."
  @spec image_url(String.t(), keyword()) :: t()
  def image_url(url, opts \\ []) do
    %__MODULE__{
      kind: :image,
      image: %{url: url, media_type: opts[:media_type], detail: opts[:detail]}
    }
  end

  @doc "Create an image content part from binary data."
  @spec image_data(binary(), String.t(), keyword()) :: t()
  def image_data(data, media_type \\ "image/png", opts \\ []) do
    %__MODULE__{
      kind: :image,
      image: %{data: data, media_type: media_type, detail: opts[:detail]}
    }
  end

  @doc "Create a tool call content part."
  @spec tool_call(String.t(), String.t(), map() | String.t(), String.t()) :: t()
  def tool_call(id, name, arguments, type \\ "function") do
    %__MODULE__{
      kind: :tool_call,
      tool_call: %{id: id, name: name, arguments: arguments, type: type}
    }
  end

  @doc "Create a tool result content part."
  @spec tool_result(String.t(), String.t() | map(), boolean()) :: t()
  def tool_result(tool_call_id, content, is_error \\ false) do
    %__MODULE__{
      kind: :tool_result,
      tool_result: %{tool_call_id: tool_call_id, content: content, is_error: is_error}
    }
  end

  @doc "Create a thinking content part."
  @spec thinking(String.t(), String.t() | nil) :: t()
  def thinking(text, signature \\ nil) do
    %__MODULE__{
      kind: :thinking,
      thinking: %{text: text, signature: signature, redacted: false}
    }
  end

  @doc "Create a redacted thinking content part."
  @spec redacted_thinking(String.t()) :: t()
  def redacted_thinking(data) do
    %__MODULE__{
      kind: :redacted_thinking,
      thinking: %{text: data, signature: nil, redacted: true}
    }
  end
end
