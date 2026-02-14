defmodule Attractor.Pipeline.Config do
  @moduledoc """
  Configuration for a pipeline run.
  """

  @type t :: %__MODULE__{
          logs_root: String.t(),
          interviewer: module() | nil,
          interviewer_opts: keyword(),
          backend: module() | nil,
          backend_opts: keyword(),
          transforms: [module()],
          extra_rules: [module()],
          handler_overrides: %{String.t() => module()},
          initial_context: %{String.t() => term()}
        }

  defstruct logs_root: "",
            interviewer: nil,
            interviewer_opts: [],
            backend: nil,
            backend_opts: [],
            transforms: [],
            extra_rules: [],
            handler_overrides: %{},
            initial_context: %{}
end
