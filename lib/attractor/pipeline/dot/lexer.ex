defmodule Attractor.Pipeline.DOT.Lexer do
  @moduledoc """
  NimbleParsec-based tokenizer for DOT subset.
  Produces a flat list of tokens: keywords, identifiers, strings, numbers,
  durations, arrows, brackets, etc.
  """

  import NimbleParsec

  # Whitespace (skip)
  ws = ascii_string([?\s, ?\t, ?\n, ?\r], min: 1) |> ignore() |> label("whitespace")

  optional_ws = optional(ws)

  # Identifiers and keywords: [A-Za-z_][A-Za-z0-9_]*
  # We parse all word-like tokens as identifiers first, then classify in post-processing
  word =
    ascii_char([?A..?Z, ?a..?z, ?_])
    |> repeat(ascii_char([?A..?Z, ?a..?z, ?0..?9, ?_]))
    |> reduce({List, :to_string, []})
    |> unwrap_and_tag(:word)
    |> label("word")

  # String: "..." with escapes
  escape_sequence =
    string("\\")
    |> choice([
      string("\"") |> replace(?"),
      string("n") |> replace(?\n),
      string("t") |> replace(?\t),
      string("\\") |> replace(?\\)
    ])

  string_char = choice([escape_sequence, utf8_char([{:not, ?\"}, {:not, ?\\}])])

  quoted_string =
    ignore(string("\""))
    |> repeat(string_char)
    |> ignore(string("\""))
    |> reduce({List, :to_string, []})
    |> unwrap_and_tag(:string)
    |> label("quoted string")

  # Numbers
  sign = ascii_char([?-, ?+])

  float_num =
    optional(sign)
    |> ascii_string([?0..?9], min: 0)
    |> string(".")
    |> ascii_string([?0..?9], min: 1)
    |> reduce({__MODULE__, :parse_float_tokens, []})
    |> unwrap_and_tag(:float)
    |> label("float")

  integer_num =
    optional(sign)
    |> ascii_string([?0..?9], min: 1)
    |> reduce({__MODULE__, :parse_int_tokens, []})
    |> unwrap_and_tag(:integer)
    |> label("integer")

  # Punctuation and operators
  arrow = string("->") |> replace(:arrow) |> label("->")
  lbracket = string("[") |> replace(:lbracket)
  rbracket = string("]") |> replace(:rbracket)
  lbrace = string("{") |> replace(:lbrace)
  rbrace = string("}") |> replace(:rbrace)
  equals = string("=") |> replace(:equals)
  comma = string(",") |> replace(:comma)
  semicolon = string(";") |> replace(:semicolon)
  dot = string(".") |> replace(:dot)

  # Token: one of the above, with optional whitespace around it.
  # Order matters: longer matches first.
  token =
    optional_ws
    |> choice([
      arrow,
      quoted_string,
      float_num,
      integer_num,
      lbracket,
      rbracket,
      lbrace,
      rbrace,
      equals,
      comma,
      semicolon,
      dot,
      word
    ])
    |> concat(optional_ws)

  defparsec(:tokenize_raw, repeat(token) |> eos())

  @keywords %{
    "digraph" => :digraph,
    "subgraph" => :subgraph,
    "graph" => :graph_kw,
    "node" => :node_kw,
    "edge" => :edge_kw,
    "true" => {:boolean, true},
    "false" => {:boolean, false}
  }

  @spec tokenize(String.t()) ::
          {:ok, [any()], String.t(), map(), {pos_integer(), pos_integer()}, pos_integer()}
          | {:error, any(), String.t(), map(), {pos_integer(), pos_integer()}, pos_integer()}
  def tokenize(input) do
    case tokenize_raw(input) do
      {:ok, raw_tokens, rest, ctx, line, offset} ->
        tokens = classify_words(raw_tokens)
        {:ok, tokens, rest, ctx, line, offset}

      error ->
        error
    end
  end

  defp classify_words(tokens) do
    Enum.map(tokens, fn
      {:word, text} ->
        case Map.get(@keywords, text) do
          nil -> {:identifier, text}
          keyword -> keyword
        end

      other ->
        other
    end)
  end

  @doc false
  def parse_float_tokens(parts) do
    parts |> Enum.map(&to_string_part/1) |> Enum.join() |> String.to_float()
  end

  @doc false
  def parse_int_tokens(parts) do
    parts |> Enum.map(&to_string_part/1) |> Enum.join() |> String.to_integer()
  end

  defp to_string_part(i) when is_integer(i), do: <<i::utf8>>
  defp to_string_part(s) when is_binary(s), do: s
end
