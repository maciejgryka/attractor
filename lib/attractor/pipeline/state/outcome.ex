defmodule Attractor.Pipeline.State.Outcome do
  @moduledoc """
  The result of executing a node handler. Drives routing decisions and state updates.
  """

  @type status :: :success | :partial_success | :retry | :fail | :skipped

  @type t :: %__MODULE__{
          status: status(),
          preferred_label: String.t(),
          suggested_next_ids: [String.t()],
          context_updates: %{String.t() => any()},
          notes: String.t(),
          failure_reason: String.t()
        }

  @enforce_keys [:status]
  defstruct status: :success,
            preferred_label: "",
            suggested_next_ids: [],
            context_updates: %{},
            notes: "",
            failure_reason: ""

  @valid_statuses [:success, :partial_success, :retry, :fail, :skipped]

  @spec new(status(), keyword()) :: t()
  def new(status, opts \\ []) when status in @valid_statuses do
    %__MODULE__{
      status: status,
      preferred_label: Keyword.get(opts, :preferred_label, ""),
      suggested_next_ids: Keyword.get(opts, :suggested_next_ids, []),
      context_updates: Keyword.get(opts, :context_updates, %{}),
      notes: Keyword.get(opts, :notes, ""),
      failure_reason: Keyword.get(opts, :failure_reason, "")
    }
  end

  @spec success(keyword()) :: t()
  def success(opts \\ []), do: new(:success, opts)

  @spec fail(String.t(), keyword()) :: t()
  def fail(reason, opts \\ []), do: new(:fail, Keyword.put(opts, :failure_reason, reason))

  @spec success?(t()) :: boolean()
  def success?(%__MODULE__{status: status}), do: status in [:success, :partial_success]
end
