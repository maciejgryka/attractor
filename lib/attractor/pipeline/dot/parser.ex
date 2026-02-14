defmodule Attractor.Pipeline.DOT.Parser do
  @moduledoc """
  Recursive descent parser: token list -> AST.
  Parses the BNF grammar from Section 2.2 of the spec.
  """

  alias Attractor.Pipeline.DOT.{AST, CommentStripper, Lexer}

  @spec parse(String.t()) :: {:ok, AST.Graph.t()} | {:error, String.t()}
  def parse(source) do
    stripped = CommentStripper.strip(source)

    case Lexer.tokenize(stripped) do
      {:ok, tokens, "", _, _, _} ->
        parse_tokens(tokens)

      {:error, msg, rest, _, _, _} ->
        {:error, "Lexer error: #{msg}, near: #{String.slice(rest, 0, 50)}"}
    end
  end

  defp parse_tokens(tokens) do
    case tokens do
      [:digraph, {:identifier, name}, :lbrace | rest] ->
        case parse_statements(rest, []) do
          {:ok, stmts, [:rbrace | _remaining]} ->
            {:ok, %AST.Graph{name: name, statements: stmts}}

          {:ok, stmts, []} ->
            # tolerate missing closing brace at end
            {:ok, %AST.Graph{name: name, statements: stmts}}

          {:error, _} = err ->
            err
        end

      [:digraph, :lbrace | rest] ->
        case parse_statements(rest, []) do
          {:ok, stmts, [:rbrace | _]} ->
            {:ok, %AST.Graph{name: "", statements: stmts}}

          {:ok, stmts, []} ->
            {:ok, %AST.Graph{name: "", statements: stmts}}

          {:error, _} = err ->
            err
        end

      _ ->
        {:error, "Expected 'digraph' at start of input"}
    end
  end

  defp parse_statements([:rbrace | _] = tokens, acc) do
    {:ok, Enum.reverse(acc), tokens}
  end

  defp parse_statements([], acc) do
    {:ok, Enum.reverse(acc), []}
  end

  defp parse_statements(tokens, acc) do
    # Skip optional semicolons
    tokens = skip_semicolons(tokens)

    case tokens do
      [:rbrace | _] ->
        {:ok, Enum.reverse(acc), tokens}

      [] ->
        {:ok, Enum.reverse(acc), []}

      _ ->
        case parse_statement(tokens) do
          {:ok, stmt, rest} ->
            rest = skip_semicolons(rest)
            parse_statements(rest, [stmt | acc])

          {:error, _} = err ->
            err
        end
    end
  end

  defp skip_semicolons([:semicolon | rest]), do: skip_semicolons(rest)
  defp skip_semicolons(tokens), do: tokens

  defp parse_statement([:graph_kw, :lbracket | rest]) do
    case parse_attr_list(rest) do
      {:ok, attrs, rest} -> {:ok, %AST.GraphAttrStmt{attrs: attrs}, rest}
      {:error, _} = err -> err
    end
  end

  defp parse_statement([:node_kw, :lbracket | rest]) do
    case parse_attr_list(rest) do
      {:ok, attrs, rest} -> {:ok, %AST.NodeDefaults{attrs: attrs}, rest}
      {:error, _} = err -> err
    end
  end

  defp parse_statement([:edge_kw, :lbracket | rest]) do
    case parse_attr_list(rest) do
      {:ok, attrs, rest} -> {:ok, %AST.EdgeDefaults{attrs: attrs}, rest}
      {:error, _} = err -> err
    end
  end

  defp parse_statement([:subgraph | rest]) do
    parse_subgraph(rest)
  end

  # GraphAttrDecl: Identifier = Value  (only at top level, no brackets)
  # Or NodeStmt / EdgeStmt starting with identifier
  defp parse_statement([{:identifier, id} | rest]) do
    case rest do
      # Edge chain: id -> ...
      [:arrow | _] ->
        parse_edge_stmt([{:identifier, id} | rest])

      # Node with attrs: id [...]
      [:lbracket | attr_rest] ->
        case parse_attr_list(attr_rest) do
          {:ok, attrs, rest2} ->
            # Check if this is followed by -> (edge with source attrs)
            case rest2 do
              [:arrow | _] ->
                parse_edge_stmt_from(id, attrs, rest2)

              _ ->
                {:ok, %AST.NodeStmt{id: id, attrs: attrs}, rest2}
            end

          {:error, _} = err ->
            err
        end

      # GraphAttrDecl: id = value
      [:equals | val_rest] ->
        case parse_value(val_rest) do
          {:ok, value, rest2} ->
            {:ok, %AST.GraphAttrDecl{key: id, value: value}, rest2}

          {:error, _} = err ->
            err
        end

      # Bare node statement
      _ ->
        {:ok, %AST.NodeStmt{id: id, attrs: %{}}, rest}
    end
  end

  defp parse_statement(tokens) do
    {:error, "Unexpected token in statement: #{inspect(Enum.take(tokens, 3))}"}
  end

  defp parse_subgraph(tokens) do
    {name, rest} =
      case tokens do
        [{:identifier, name}, :lbrace | rest] -> {name, rest}
        [:lbrace | rest] -> {"", rest}
        _ -> {"", tokens}
      end

    case parse_statements(rest, []) do
      {:ok, stmts, [:rbrace | rest2]} ->
        {:ok, %AST.SubgraphStmt{name: name, statements: stmts}, rest2}

      {:ok, _stmts, _} ->
        {:error, "Expected '}' to close subgraph"}

      {:error, _} = err ->
        err
    end
  end

  defp parse_edge_stmt(tokens) do
    case collect_edge_chain(tokens, []) do
      {:ok, node_ids, rest} ->
        {attrs, rest} =
          case rest do
            [:lbracket | attr_rest] ->
              case parse_attr_list(attr_rest) do
                {:ok, attrs, rest2} -> {attrs, rest2}
                {:error, _} -> {%{}, rest}
              end

            _ ->
              {%{}, rest}
          end

        {:ok, %AST.EdgeStmt{node_ids: node_ids, attrs: attrs}, rest}

      {:error, _} = err ->
        err
    end
  end

  defp parse_edge_stmt_from(first_id, _node_attrs, [:arrow | rest]) do
    # We have first_id -> ... (node_attrs are on the node, not the edge)
    case collect_edge_chain_from(rest, [first_id]) do
      {:ok, node_ids, rest2} ->
        {attrs, rest3} =
          case rest2 do
            [:lbracket | attr_rest] ->
              case parse_attr_list(attr_rest) do
                {:ok, attrs, rest3} -> {attrs, rest3}
                {:error, _} -> {%{}, rest2}
              end

            _ ->
              {%{}, rest2}
          end

        {:ok, %AST.EdgeStmt{node_ids: node_ids, attrs: attrs}, rest3}

      {:error, _} = err ->
        err
    end
  end

  defp collect_edge_chain([{:identifier, id}, :arrow | rest], acc) do
    collect_edge_chain(rest, [id | acc])
  end

  defp collect_edge_chain([{:identifier, id} | rest], acc) do
    {:ok, Enum.reverse([id | acc]), rest}
  end

  defp collect_edge_chain(_, []) do
    {:error, "Expected identifier in edge chain"}
  end

  defp collect_edge_chain(tokens, acc) do
    {:ok, Enum.reverse(acc), tokens}
  end

  defp collect_edge_chain_from([{:identifier, id}, :arrow | rest], acc) do
    collect_edge_chain_from(rest, [id | acc])
  end

  defp collect_edge_chain_from([{:identifier, id} | rest], acc) do
    {:ok, Enum.reverse([id | acc]), rest}
  end

  defp collect_edge_chain_from(tokens, acc) do
    {:ok, Enum.reverse(acc), tokens}
  end

  defp parse_attr_list(tokens) do
    parse_attrs(tokens, %{})
  end

  defp parse_attrs([:rbracket | rest], acc), do: {:ok, acc, rest}
  defp parse_attrs([], acc), do: {:ok, acc, []}

  defp parse_attrs([:comma | rest], acc) do
    parse_attrs(rest, acc)
  end

  defp parse_attrs([{:identifier, key} | rest], acc) do
    # Check for qualified key: key.sub.sub
    {full_key, rest} = collect_qualified_key(key, rest)

    case rest do
      [:equals | val_rest] ->
        case parse_value(val_rest) do
          {:ok, value, rest2} ->
            parse_attrs(rest2, Map.put(acc, full_key, value_to_string(value)))

          {:error, _} = err ->
            err
        end

      _ ->
        # Bare key (no value) — treat as boolean true
        parse_attrs(rest, Map.put(acc, full_key, "true"))
    end
  end

  defp parse_attrs(tokens, acc) do
    # If we hit something unexpected, try to be lenient
    {:ok, acc, tokens}
  end

  defp collect_qualified_key(key, [:dot, {:identifier, sub} | rest]) do
    collect_qualified_key(key <> "." <> sub, rest)
  end

  defp collect_qualified_key(key, rest), do: {key, rest}

  defp parse_value([{:string, val} | rest]), do: {:ok, val, rest}
  defp parse_value([{:integer, val} | rest]), do: {:ok, val, rest}
  defp parse_value([{:float, val} | rest]), do: {:ok, val, rest}
  defp parse_value([{:boolean, val} | rest]), do: {:ok, val, rest}
  defp parse_value([{:duration, val} | rest]), do: {:ok, val, rest}

  defp parse_value([{:identifier, val} | rest]) do
    {:ok, val, rest}
  end

  defp parse_value(tokens) do
    {:error, "Expected value, got: #{inspect(Enum.take(tokens, 3))}"}
  end

  defp value_to_string(val) when is_binary(val), do: val
  defp value_to_string(val) when is_integer(val), do: to_string(val)
  defp value_to_string(val) when is_float(val), do: to_string(val)
  defp value_to_string(true), do: "true"
  defp value_to_string(false), do: "false"
  defp value_to_string(val), do: to_string(val)
end
