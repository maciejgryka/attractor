defmodule Attractor.Agent.ExecutionEnv.ExecResult do
  @moduledoc "Result of a command execution."

  @type t :: %__MODULE__{
          stdout: String.t(),
          stderr: String.t(),
          exit_code: integer(),
          timed_out: boolean(),
          duration_ms: non_neg_integer()
        }

  defstruct stdout: "",
            stderr: "",
            exit_code: 0,
            timed_out: false,
            duration_ms: 0
end
