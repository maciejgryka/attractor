defmodule Attractor.Agent.Turn do
  @moduledoc "Union type for all conversation turn types."

  alias Attractor.Agent.Turn.{
    AssistantTurn,
    SteeringTurn,
    SystemTurn,
    ToolResultsTurn,
    UserTurn
  }

  @type t ::
          UserTurn.t()
          | AssistantTurn.t()
          | ToolResultsTurn.t()
          | SystemTurn.t()
          | SteeringTurn.t()

  @doc "Returns the turn type as an atom."
  @spec type(t()) :: :user | :assistant | :tool_results | :system | :steering
  def type(%UserTurn{}), do: :user
  def type(%AssistantTurn{}), do: :assistant
  def type(%ToolResultsTurn{}), do: :tool_results
  def type(%SystemTurn{}), do: :system
  def type(%SteeringTurn{}), do: :steering

  @doc "Returns the timestamp of a turn."
  @spec timestamp(t()) :: DateTime.t()
  def timestamp(turn), do: turn.timestamp
end
