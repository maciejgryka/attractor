defmodule Attractor.Agent.Session.State do
  @moduledoc "Session lifecycle state and configuration."

  @type session_state :: :idle | :processing | :awaiting_input | :closed

  @type t :: %__MODULE__{
          id: String.t(),
          state: session_state(),
          config: Attractor.Agent.Session.Config.t(),
          history: [Attractor.Agent.Turn.t()],
          steering_queue: :queue.queue(String.t()),
          followup_queue: :queue.queue(String.t()),
          subagents: %{String.t() => map()},
          round_count: non_neg_integer(),
          abort_signaled: boolean(),
          depth: non_neg_integer()
        }

  defstruct id: nil,
            state: :idle,
            config: nil,
            history: [],
            steering_queue: :queue.new(),
            followup_queue: :queue.new(),
            subagents: %{},
            round_count: 0,
            abort_signaled: false,
            depth: 0
end

defmodule Attractor.Agent.Session.Config do
  @moduledoc "Session configuration with sensible defaults."

  @type t :: %__MODULE__{
          max_turns: non_neg_integer(),
          max_tool_rounds_per_input: non_neg_integer(),
          default_command_timeout_ms: non_neg_integer(),
          max_command_timeout_ms: non_neg_integer(),
          reasoning_effort: String.t() | nil,
          tool_output_limits: %{String.t() => non_neg_integer()},
          tool_line_limits: %{String.t() => non_neg_integer()},
          enable_loop_detection: boolean(),
          loop_detection_window: non_neg_integer(),
          max_subagent_depth: non_neg_integer(),
          user_instructions: String.t() | nil
        }

  defstruct max_turns: 0,
            max_tool_rounds_per_input: 0,
            default_command_timeout_ms: 10_000,
            max_command_timeout_ms: 600_000,
            reasoning_effort: nil,
            tool_output_limits: %{},
            tool_line_limits: %{},
            enable_loop_detection: true,
            loop_detection_window: 10,
            max_subagent_depth: 1,
            user_instructions: nil

  @spec new(keyword()) :: t()
  def new(opts \\ []) do
    struct!(__MODULE__, opts)
  end
end
