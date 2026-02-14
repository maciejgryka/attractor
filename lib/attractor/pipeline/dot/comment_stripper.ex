defmodule Attractor.Pipeline.DOT.CommentStripper do
  @moduledoc """
  Strips // line comments and /* block */ comments from DOT source.
  Uses simple string scanning, not NimbleParsec.
  """

  @spec strip(String.t()) :: String.t()
  def strip(source) do
    source
    |> strip_block_comments()
    |> strip_line_comments()
  end

  defp strip_block_comments(source) do
    do_strip_block(source, false, "")
  end

  defp do_strip_block("", _in_string, acc), do: acc

  defp do_strip_block(<<"\\\"", rest::binary>>, true, acc) do
    do_strip_block(rest, true, acc <> "\\\"")
  end

  defp do_strip_block(<<"\"", rest::binary>>, in_string, acc) do
    do_strip_block(rest, !in_string, acc <> "\"")
  end

  defp do_strip_block(<<"/*", rest::binary>>, false, acc) do
    case skip_block_comment(rest) do
      {:ok, remaining} -> do_strip_block(remaining, false, acc)
      :error -> acc
    end
  end

  defp do_strip_block(<<c::utf8, rest::binary>>, in_string, acc) do
    do_strip_block(rest, in_string, acc <> <<c::utf8>>)
  end

  defp skip_block_comment(""), do: :error
  defp skip_block_comment(<<"*/", rest::binary>>), do: {:ok, rest}
  defp skip_block_comment(<<_::utf8, rest::binary>>), do: skip_block_comment(rest)

  defp strip_line_comments(source) do
    source
    |> String.split("\n")
    |> Enum.map(&strip_line_comment/1)
    |> Enum.join("\n")
  end

  defp strip_line_comment(line) do
    do_strip_line(line, false, "")
  end

  defp do_strip_line("", _in_string, acc), do: acc

  defp do_strip_line(<<"\\\"", rest::binary>>, true, acc) do
    do_strip_line(rest, true, acc <> "\\\"")
  end

  defp do_strip_line(<<"\"", rest::binary>>, in_string, acc) do
    do_strip_line(rest, !in_string, acc <> "\"")
  end

  defp do_strip_line(<<"//", _rest::binary>>, false, acc), do: acc

  defp do_strip_line(<<c::utf8, rest::binary>>, in_string, acc) do
    do_strip_line(rest, in_string, acc <> <<c::utf8>>)
  end
end
