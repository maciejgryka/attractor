defmodule Attractor.Pipeline.Validation.Diagnostic do
  @moduledoc """
  A validation diagnostic produced by lint rules.
  """

  @type severity :: :error | :warning | :info

  @type t :: %__MODULE__{
          rule: String.t(),
          severity: severity(),
          message: String.t(),
          node_id: String.t() | nil,
          edge: {String.t(), String.t()} | nil,
          fix: String.t() | nil
        }

  @enforce_keys [:rule, :severity, :message]
  defstruct rule: "",
            severity: :error,
            message: "",
            node_id: nil,
            edge: nil,
            fix: nil

  @spec error(String.t(), String.t(), keyword()) :: t()
  def error(rule, message, opts \\ []) do
    %__MODULE__{
      rule: rule,
      severity: :error,
      message: message,
      node_id: Keyword.get(opts, :node_id),
      edge: Keyword.get(opts, :edge),
      fix: Keyword.get(opts, :fix)
    }
  end

  @spec warning(String.t(), String.t(), keyword()) :: t()
  def warning(rule, message, opts \\ []) do
    %__MODULE__{
      rule: rule,
      severity: :warning,
      message: message,
      node_id: Keyword.get(opts, :node_id),
      edge: Keyword.get(opts, :edge),
      fix: Keyword.get(opts, :fix)
    }
  end

  @spec info(String.t(), String.t(), keyword()) :: t()
  def info(rule, message, opts \\ []) do
    %__MODULE__{
      rule: rule,
      severity: :info,
      message: message,
      node_id: Keyword.get(opts, :node_id),
      edge: Keyword.get(opts, :edge),
      fix: Keyword.get(opts, :fix)
    }
  end
end
