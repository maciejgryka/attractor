defmodule Attractor.Pipeline.Stylesheet.Parser do
  @moduledoc """
  Parses the CSS-like model stylesheet mini-language.

  Grammar:
    Stylesheet    ::= Rule+
    Rule          ::= Selector '{' Declaration ( ';' Declaration )* ';'? '}'
    Selector      ::= '*' | '#' Identifier | '.' ClassName
    Declaration   ::= Property ':' PropertyValue
  """

  alias Attractor.Pipeline.Stylesheet.{Rule, Selector}

  @spec parse(String.t()) :: {:ok, [Rule.t()]} | {:error, String.t()}
  def parse(""), do: {:ok, []}
  def parse(nil), do: {:ok, []}

  def parse(source) do
    source = String.trim(source)
    if source == "", do: {:ok, []}, else: parse_rules(source, [])
  end

  defp parse_rules("", acc), do: {:ok, Enum.reverse(acc)}

  defp parse_rules(source, acc) do
    source = String.trim(source)
    if source == "", do: {:ok, Enum.reverse(acc)}, else: parse_rule(source, acc)
  end

  defp parse_rule(source, acc) do
    with {:ok, selector, rest} <- parse_selector(source),
         rest <- skip_ws(rest),
         {:ok, rest} <- expect_char(rest, "{"),
         {:ok, declarations, rest} <- parse_declarations(rest),
         rest <- skip_ws(rest),
         {:ok, rest} <- expect_char(rest, "}") do
      rule = %Rule{selector: selector, declarations: declarations}
      parse_rules(rest, [rule | acc])
    end
  end

  defp parse_selector(source) do
    source = skip_ws(source)

    case source do
      "*" <> rest ->
        {:ok, Selector.universal(), rest}

      "#" <> rest ->
        {name, rest} = take_identifier(rest)

        if name == "" do
          {:error, "Expected identifier after '#'"}
        else
          {:ok, Selector.id(name), rest}
        end

      "." <> rest ->
        {name, rest} = take_class_name(rest)

        if name == "" do
          {:error, "Expected class name after '.'"}
        else
          {:ok, Selector.class(name), rest}
        end

      _ ->
        {:error, "Expected selector (*, #id, or .class), got: #{String.slice(source, 0, 20)}"}
    end
  end

  defp parse_declarations(source, acc \\ %{}) do
    source = skip_ws(source)

    case source do
      "}" <> _ ->
        {:ok, acc, source}

      "" ->
        {:ok, acc, ""}

      _ ->
        case parse_declaration(source) do
          {:ok, key, value, rest} ->
            rest = skip_ws(rest)
            rest = if String.starts_with?(rest, ";"), do: String.slice(rest, 1..-1//1), else: rest
            parse_declarations(rest, Map.put(acc, key, value))

          {:error, _} = err ->
            err
        end
    end
  end

  defp parse_declaration(source) do
    source = skip_ws(source)
    {prop, rest} = take_property(source)

    if prop == "" do
      {:error, "Expected property name"}
    else
      rest = skip_ws(rest)

      case rest do
        ":" <> rest ->
          rest = skip_ws(rest)
          {value, rest} = take_value(rest)
          {:ok, prop, value, rest}

        _ ->
          {:error, "Expected ':' after property '#{prop}'"}
      end
    end
  end

  defp take_identifier(source) do
    take_while(source, fn c ->
      (c >= ?a && c <= ?z) || (c >= ?A && c <= ?Z) || (c >= ?0 && c <= ?9) || c == ?_
    end)
  end

  defp take_class_name(source) do
    take_while(source, fn c ->
      (c >= ?a && c <= ?z) || (c >= ?0 && c <= ?9) || c == ?-
    end)
  end

  defp take_property(source) do
    take_while(source, fn c ->
      (c >= ?a && c <= ?z) || (c >= ?A && c <= ?Z) || c == ?_ || (c >= ?0 && c <= ?9)
    end)
  end

  defp take_value(source) do
    take_while(source, fn c ->
      c != ?; && c != ?} && c != ?\n && c != ?\r
    end)
    |> then(fn {val, rest} -> {String.trim(val), rest} end)
  end

  defp take_while(source, pred) do
    do_take_while(source, pred, "")
  end

  defp do_take_while("", _pred, acc), do: {acc, ""}

  defp do_take_while(<<c::utf8, rest::binary>>, pred, acc) do
    if pred.(c) do
      do_take_while(rest, pred, acc <> <<c::utf8>>)
    else
      {acc, <<c::utf8, rest::binary>>}
    end
  end

  defp skip_ws(source) do
    String.trim_leading(source)
  end

  defp expect_char(source, char) do
    if String.starts_with?(source, char) do
      {:ok, String.slice(source, String.length(char)..-1//1)}
    else
      {:error, "Expected '#{char}', got: #{String.slice(source, 0, 20)}"}
    end
  end
end
