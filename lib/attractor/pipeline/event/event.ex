defmodule Attractor.Pipeline.Event do
  @moduledoc """
  Pipeline event structs for observability.
  """

  defmodule PipelineStarted do
    defstruct [:name, :id, :timestamp]
  end

  defmodule PipelineCompleted do
    defstruct [:duration_ms, :artifact_count, :timestamp]
  end

  defmodule PipelineFailed do
    defstruct [:error, :duration_ms, :timestamp]
  end

  defmodule StageStarted do
    defstruct [:name, :index, :node_id, :timestamp]
  end

  defmodule StageCompleted do
    defstruct [:name, :index, :node_id, :duration_ms, :timestamp]
  end

  defmodule StageFailed do
    defstruct [:name, :index, :node_id, :error, :will_retry, :timestamp]
  end

  defmodule StageRetrying do
    defstruct [:name, :index, :node_id, :attempt, :delay_ms, :timestamp]
  end

  defmodule ParallelStarted do
    defstruct [:branch_count, :timestamp]
  end

  defmodule ParallelBranchStarted do
    defstruct [:branch, :index, :timestamp]
  end

  defmodule ParallelBranchCompleted do
    defstruct [:branch, :index, :duration_ms, :success, :timestamp]
  end

  defmodule ParallelCompleted do
    defstruct [:duration_ms, :success_count, :failure_count, :timestamp]
  end

  defmodule InterviewStarted do
    defstruct [:question, :stage, :timestamp]
  end

  defmodule InterviewCompleted do
    defstruct [:question, :answer, :duration_ms, :timestamp]
  end

  defmodule InterviewTimeout do
    defstruct [:question, :stage, :duration_ms, :timestamp]
  end

  defmodule CheckpointSaved do
    defstruct [:node_id, :timestamp]
  end
end
