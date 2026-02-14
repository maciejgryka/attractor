defmodule Attractor.Agent.SessionTest do
  use ExUnit.Case, async: true

  alias Attractor.Agent.Session
  alias Attractor.Agent.Session.{Config, State}
  alias Attractor.Agent.Profile.Anthropic
  alias Attractor.Agent.ExecutionEnv.Local
  alias Attractor.Agent.EventEmitter
  alias Attractor.LLM.{Response, Message, ContentPart, FinishReason, Usage}

  setup do
    tmp_dir = Path.join(System.tmp_dir!(), "attractor_session_test_#{:rand.uniform(100_000)}")
    File.mkdir_p!(tmp_dir)

    on_exit(fn -> File.rm_rf!(tmp_dir) end)

    {:ok, tmp_dir: tmp_dir}
  end

  defp make_text_response(text) do
    %Response{
      id: "resp_#{:rand.uniform(100_000)}",
      model: "test-model",
      provider: "anthropic",
      message: %Message{
        role: :assistant,
        content: [ContentPart.text(text)]
      },
      finish_reason: FinishReason.new(:stop),
      usage: %Usage{}
    }
  end

  defp make_tool_call_response(tool_name, args) do
    %Response{
      id: "resp_#{:rand.uniform(100_000)}",
      model: "test-model",
      provider: "anthropic",
      message: %Message{
        role: :assistant,
        content: [
          ContentPart.text("Let me use a tool."),
          ContentPart.tool_call("tc_#{:rand.uniform(100_000)}", tool_name, args)
        ]
      },
      finish_reason: FinishReason.new(:tool_calls),
      usage: %Usage{}
    }
  end

  test "session starts in idle state", %{tmp_dir: tmp_dir} do
    profile = Anthropic.new()
    env = Local.new(working_dir: tmp_dir)
    complete_fn = fn _request -> {:ok, make_text_response("Hello!")} end

    {:ok, pid} =
      Session.start_link(
        profile: profile,
        exec_env: env,
        complete_fn: complete_fn,
        name: nil
      )

    state = Session.get_state(pid)
    assert state.state == :idle
  end

  test "submit processes input and returns to idle", %{tmp_dir: tmp_dir} do
    profile = Anthropic.new()
    env = Local.new(working_dir: tmp_dir)
    complete_fn = fn _request -> {:ok, make_text_response("I completed your task.")} end

    {:ok, pid} =
      Session.start_link(
        profile: profile,
        exec_env: env,
        complete_fn: complete_fn,
        name: nil
      )

    :ok = Session.submit(pid, "Do something")

    # Give it time to process
    Process.sleep(200)

    state = Session.get_state(pid)
    assert state.state == :idle

    history = Session.get_history(pid)
    assert length(history) >= 2
    assert hd(history).__struct__ == Attractor.Agent.Turn.UserTurn
  end

  test "session handles tool calls and loops", %{tmp_dir: tmp_dir} do
    profile = Anthropic.new()
    env = Local.new(working_dir: tmp_dir)

    # First call: tool call to write_file
    # Second call: text response
    call_count = :counters.new(1, [:atomics])

    complete_fn = fn _request ->
      count = :counters.get(call_count, 1)
      :counters.add(call_count, 1, 1)

      if count == 0 do
        {:ok,
         make_tool_call_response("write_file", %{
           "file_path" => Path.join(tmp_dir, "test.txt"),
           "content" => "Hello from agent!"
         })}
      else
        {:ok, make_text_response("Done! I wrote the file.")}
      end
    end

    {:ok, pid} =
      Session.start_link(
        profile: profile,
        exec_env: env,
        complete_fn: complete_fn,
        name: nil
      )

    :ok = Session.submit(pid, "Create a test file")
    Process.sleep(500)

    # Verify the file was created
    assert File.exists?(Path.join(tmp_dir, "test.txt"))
    assert File.read!(Path.join(tmp_dir, "test.txt")) == "Hello from agent!"

    state = Session.get_state(pid)
    assert state.state == :idle
    assert state.round_count == 1
  end

  test "round limit stops the loop", %{tmp_dir: tmp_dir} do
    profile = Anthropic.new()
    env = Local.new(working_dir: tmp_dir)

    # Always return tool calls (infinite loop without limit)
    complete_fn = fn _request ->
      {:ok,
       make_tool_call_response("shell", %{"command" => "echo hello"})}
    end

    config = Config.new(max_tool_rounds_per_input: 2)

    {:ok, pid} =
      Session.start_link(
        profile: profile,
        exec_env: env,
        complete_fn: complete_fn,
        config: config,
        name: nil
      )

    :ok = Session.submit(pid, "Do something repeatedly")
    Process.sleep(1000)

    state = Session.get_state(pid)
    assert state.state == :idle
    assert state.round_count <= 2
  end

  test "steer injects message between tool rounds", %{tmp_dir: tmp_dir} do
    profile = Anthropic.new()
    env = Local.new(working_dir: tmp_dir)

    call_count = :counters.new(1, [:atomics])

    complete_fn = fn _request ->
      count = :counters.get(call_count, 1)
      :counters.add(call_count, 1, 1)

      if count == 0 do
        {:ok, make_tool_call_response("shell", %{"command" => "echo working"})}
      else
        {:ok, make_text_response("Done with steering!")}
      end
    end

    {:ok, pid} =
      Session.start_link(
        profile: profile,
        exec_env: env,
        complete_fn: complete_fn,
        name: nil
      )

    # Queue a steering message before submit
    Session.steer(pid, "Focus on tests only")
    :ok = Session.submit(pid, "Do something")
    Process.sleep(500)

    history = Session.get_history(pid)

    # Should have a steering turn in history
    steering_turns =
      Enum.filter(history, fn turn ->
        turn.__struct__ == Attractor.Agent.Turn.SteeringTurn
      end)

    assert length(steering_turns) >= 1
  end

  test "abort transitions to closed", %{tmp_dir: tmp_dir} do
    profile = Anthropic.new()
    env = Local.new(working_dir: tmp_dir)
    complete_fn = fn _request -> {:ok, make_text_response("Hello")} end

    {:ok, pid} =
      Session.start_link(
        profile: profile,
        exec_env: env,
        complete_fn: complete_fn,
        name: nil
      )

    Session.abort(pid)
    Process.sleep(100)

    state = Session.get_state(pid)
    assert state.state == :closed
  end

  test "submit returns error when session is closed", %{tmp_dir: tmp_dir} do
    profile = Anthropic.new()
    env = Local.new(working_dir: tmp_dir)
    complete_fn = fn _request -> {:ok, make_text_response("Hello")} end

    {:ok, pid} =
      Session.start_link(
        profile: profile,
        exec_env: env,
        complete_fn: complete_fn,
        name: nil
      )

    Session.close(pid)
    Process.sleep(100)

    assert {:error, {:invalid_state, :closed}} = Session.submit(pid, "test")
  end

  test "event subscription receives events", %{tmp_dir: tmp_dir} do
    profile = Anthropic.new()
    env = Local.new(working_dir: tmp_dir)
    complete_fn = fn _request -> {:ok, make_text_response("Hello!")} end

    id = "test-events-#{:rand.uniform(100_000)}"

    EventEmitter.subscribe(id)

    {:ok, pid} =
      Session.start_link(
        id: id,
        profile: profile,
        exec_env: env,
        complete_fn: complete_fn,
        name: nil
      )

    :ok = Session.submit(pid, "test")
    Process.sleep(300)

    # Collect events
    events = collect_events()
    event_kinds = Enum.map(events, fn {:agent_event, e} -> e.kind end)

    assert :session_start in event_kinds
    assert :user_input in event_kinds
    assert :assistant_text_end in event_kinds
  end

  defp collect_events(acc \\ []) do
    receive do
      {:agent_event, _} = event -> collect_events([event | acc])
    after
      100 -> Enum.reverse(acc)
    end
  end
end
