defmodule Attractor.Agent.Subagent.Handle do
  @moduledoc "Subagent handle and result structs."

  @type t :: %__MODULE__{
          id: String.t(),
          session_pid: pid(),
          status: :running | :completed | :failed
        }

  defstruct [:id, :session_pid, status: :running]
end

defmodule Attractor.Agent.Subagent.Result do
  @moduledoc "Result returned when a subagent completes."

  @type t :: %__MODULE__{
          output: String.t(),
          success: boolean(),
          turns_used: non_neg_integer()
        }

  defstruct output: "", success: false, turns_used: 0
end
