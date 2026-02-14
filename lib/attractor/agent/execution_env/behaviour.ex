defmodule Attractor.Agent.ExecutionEnv.Behaviour do
  @moduledoc "Behaviour defining the execution environment interface."

  alias Attractor.Agent.ExecutionEnv.ExecResult

  @type dir_entry :: %{name: String.t(), is_dir: boolean(), size: non_neg_integer() | nil}

  @callback read_file(
              env :: term(),
              path :: String.t(),
              offset :: non_neg_integer() | nil,
              limit :: non_neg_integer() | nil
            ) ::
              {:ok, String.t()} | {:error, term()}

  @callback write_file(env :: term(), path :: String.t(), content :: String.t()) ::
              :ok | {:error, term()}

  @callback file_exists?(env :: term(), path :: String.t()) :: boolean()

  @callback list_directory(env :: term(), path :: String.t(), depth :: non_neg_integer()) ::
              {:ok, [dir_entry()]} | {:error, term()}

  @callback exec_command(
              env :: term(),
              command :: String.t(),
              timeout_ms :: non_neg_integer(),
              working_dir :: String.t() | nil,
              env_vars :: %{String.t() => String.t()} | nil
            ) :: ExecResult.t()

  @callback grep(env :: term(), pattern :: String.t(), path :: String.t(), options :: keyword()) ::
              {:ok, String.t()} | {:error, term()}

  @callback glob(env :: term(), pattern :: String.t(), path :: String.t()) ::
              {:ok, [String.t()]} | {:error, term()}

  @callback working_directory(env :: term()) :: String.t()

  @callback platform(env :: term()) :: String.t()

  @callback os_version(env :: term()) :: String.t()
end
