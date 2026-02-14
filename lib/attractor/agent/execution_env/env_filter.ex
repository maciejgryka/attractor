defmodule Attractor.Agent.ExecutionEnv.EnvFilter do
  @moduledoc """
  Filters environment variables to exclude sensitive values (API keys, secrets, tokens)
  while preserving core system variables.
  """

  @sensitive_patterns [
    ~r/_API_KEY$/i,
    ~r/_SECRET$/i,
    ~r/_TOKEN$/i,
    ~r/_PASSWORD$/i,
    ~r/_CREDENTIAL$/i,
    ~r/^API_KEY$/i,
    ~r/^SECRET$/i,
    ~r/^TOKEN$/i,
    ~r/^PASSWORD$/i
  ]

  @always_include ~w(
    PATH HOME USER SHELL LANG TERM TMPDIR TEMP TMP
    GOPATH GOROOT CARGO_HOME RUSTUP_HOME NVM_DIR
    PYENV_ROOT RBENV_ROOT ASDF_DATA_DIR
    XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME
    EDITOR VISUAL PAGER
    LC_ALL LC_CTYPE LANGUAGE
    MIX_HOME HEX_HOME
    HOSTNAME
  )

  @type policy :: :inherit_core | :inherit_all | :inherit_none

  @doc "Filter environment variables according to the given policy."
  @spec filter(policy()) :: [{String.t(), String.t()}]
  def filter(:inherit_all) do
    System.get_env()
    |> Enum.reject(fn {k, _v} -> sensitive?(k) end)
    |> Enum.to_list()
  end

  def filter(:inherit_none) do
    # Only PATH is essential for command execution
    case System.get_env("PATH") do
      nil -> []
      path -> [{"PATH", path}]
    end
  end

  def filter(:inherit_core) do
    System.get_env()
    |> Enum.filter(fn {k, _v} -> core_var?(k) end)
    |> Enum.to_list()
  end

  @doc "Returns filtered env as a map."
  @spec filter_map(policy()) :: %{String.t() => String.t()}
  def filter_map(policy \\ :inherit_all) do
    policy |> filter() |> Map.new()
  end

  defp sensitive?(name) do
    Enum.any?(@sensitive_patterns, &Regex.match?(&1, name))
  end

  defp core_var?(name) do
    name in @always_include and not sensitive?(name)
  end
end
