defmodule Attractor.Pipeline.DOT.AST do
  @moduledoc """
  AST structs produced by the DOT parser.
  """

  defmodule Graph do
    @moduledoc "Top-level digraph AST node."
    @type t :: %__MODULE__{name: String.t(), statements: [any()]}
    defstruct name: "", statements: []
  end

  defmodule NodeStmt do
    @moduledoc "Node declaration: `id [attrs]`"
    @type t :: %__MODULE__{id: String.t(), attrs: %{String.t() => any()}}
    defstruct id: "", attrs: %{}
  end

  defmodule EdgeStmt do
    @moduledoc "Edge declaration: `a -> b -> c [attrs]`"
    @type t :: %__MODULE__{node_ids: [String.t()], attrs: %{String.t() => any()}}
    defstruct node_ids: [], attrs: %{}
  end

  defmodule SubgraphStmt do
    @moduledoc "Subgraph block: `subgraph name { stmts }`"
    @type t :: %__MODULE__{
            name: String.t(),
            statements: [any()]
          }
    defstruct name: "", statements: []
  end

  defmodule GraphAttrStmt do
    @moduledoc "Graph attribute block: `graph [attrs]`"
    @type t :: %__MODULE__{attrs: %{String.t() => any()}}
    defstruct attrs: %{}
  end

  defmodule NodeDefaults do
    @moduledoc "Node defaults block: `node [attrs]`"
    @type t :: %__MODULE__{attrs: %{String.t() => any()}}
    defstruct attrs: %{}
  end

  defmodule EdgeDefaults do
    @moduledoc "Edge defaults block: `edge [attrs]`"
    @type t :: %__MODULE__{attrs: %{String.t() => any()}}
    defstruct attrs: %{}
  end

  defmodule GraphAttrDecl do
    @moduledoc "Top-level graph attribute: `key = value`"
    @type t :: %__MODULE__{key: String.t(), value: any()}
    defstruct key: "", value: nil
  end
end
