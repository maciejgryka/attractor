defmodule Attractor.Agent.ExecutionEnv.Local do
  @moduledoc """
  Local execution environment. Runs commands and file operations on the local machine.

  Shell commands use Port.open/2 with process group management for clean timeouts:
  SIGTERM -> wait 2s -> SIGKILL.
  """

  @behaviour Attractor.Agent.ExecutionEnv.Behaviour

  alias Attractor.Agent.ExecutionEnv.{ExecResult, EnvFilter}

  @type t :: %__MODULE__{
          working_dir: String.t(),
          env_policy: EnvFilter.policy()
        }

  defstruct working_dir: nil,
            env_policy: :inherit_all

  @spec new(keyword()) :: t()
  def new(opts \\ []) do
    working_dir = opts[:working_dir] || File.cwd!()
    %__MODULE__{working_dir: working_dir, env_policy: opts[:env_policy] || :inherit_all}
  end

  # --- File Operations ---

  @impl true
  def read_file(%__MODULE__{} = env, path, offset, limit) do
    full_path = resolve_path(env, path)

    case File.read(full_path) do
      {:ok, content} ->
        lines = String.split(content, "\n")
        start_line = max((offset || 1) - 1, 0)
        max_lines = limit || 2000
        selected = Enum.slice(lines, start_line, max_lines)

        numbered =
          selected
          |> Enum.with_index(start_line + 1)
          |> Enum.map_join("\n", fn {line, num} ->
            num_str = num |> Integer.to_string() |> String.pad_leading(4)
            "#{num_str} | #{line}"
          end)

        {:ok, numbered}

      {:error, :enoent} ->
        {:error, "File not found: #{full_path}"}

      {:error, :eacces} ->
        {:error, "Permission denied: #{full_path}"}

      {:error, reason} ->
        {:error, "Error reading file: #{inspect(reason)}"}
    end
  end

  @impl true
  def write_file(%__MODULE__{} = env, path, content) do
    full_path = resolve_path(env, path)
    dir = Path.dirname(full_path)

    with :ok <- File.mkdir_p(dir),
         :ok <- File.write(full_path, content) do
      :ok
    else
      {:error, :eacces} -> {:error, "Permission denied: #{full_path}"}
      {:error, reason} -> {:error, "Error writing file: #{inspect(reason)}"}
    end
  end

  @impl true
  def file_exists?(%__MODULE__{} = env, path) do
    full_path = resolve_path(env, path)
    File.exists?(full_path)
  end

  @impl true
  def list_directory(%__MODULE__{} = env, path, _depth) do
    full_path = resolve_path(env, path)

    case File.ls(full_path) do
      {:ok, entries} ->
        dir_entries =
          entries
          |> Enum.sort()
          |> Enum.map(fn name ->
            entry_path = Path.join(full_path, name)
            stat = File.stat(entry_path)

            %{
              name: name,
              is_dir: match?({:ok, %{type: :directory}}, stat),
              size:
                case stat do
                  {:ok, %{size: s}} -> s
                  _ -> nil
                end
            }
          end)

        {:ok, dir_entries}

      {:error, :enoent} ->
        {:error, "Directory not found: #{full_path}"}

      {:error, reason} ->
        {:error, "Error listing directory: #{inspect(reason)}"}
    end
  end

  # --- Command Execution ---

  @impl true
  def exec_command(%__MODULE__{} = env, command, timeout_ms, working_dir, env_vars) do
    cwd = working_dir || env.working_dir
    filtered_env = env_vars || EnvFilter.filter_map(env.env_policy)

    env_list =
      filtered_env
      |> Enum.map(fn {k, v} -> {String.to_charlist(k), String.to_charlist(v)} end)

    port_opts = [
      :binary,
      :exit_status,
      :stderr_to_stdout,
      {:cd, String.to_charlist(cwd)},
      {:env, env_list},
      {:args, ["-c", command]}
    ]

    start_time = System.monotonic_time(:millisecond)

    port = Port.open({:spawn_executable, shell_path()}, port_opts)

    os_pid =
      case Port.info(port, :os_pid) do
        {:os_pid, pid} -> pid
        nil -> nil
      end

    collect_output(port, os_pid, "", timeout_ms, start_time)
  end

  defp collect_output(port, os_pid, acc, timeout_ms, start_time) do
    elapsed = System.monotonic_time(:millisecond) - start_time
    remaining = max(timeout_ms - elapsed, 0)

    receive do
      {^port, {:data, data}} ->
        collect_output(port, os_pid, acc <> data, timeout_ms, start_time)

      {^port, {:exit_status, status}} ->
        duration = System.monotonic_time(:millisecond) - start_time

        %ExecResult{
          stdout: acc,
          stderr: "",
          exit_code: status,
          timed_out: false,
          duration_ms: duration
        }
    after
      remaining ->
        duration = System.monotonic_time(:millisecond) - start_time
        kill_process_group(os_pid)

        # Drain any remaining data
        remaining_output = drain_port(port, acc)

        %ExecResult{
          stdout: remaining_output,
          stderr: "",
          exit_code: -1,
          timed_out: true,
          duration_ms: duration
        }
    end
  end

  defp kill_process_group(nil), do: :ok

  defp kill_process_group(os_pid) do
    # Send SIGTERM to process group
    System.cmd("kill", ["-TERM", "-#{os_pid}"], stderr_to_stdout: true)

    # Wait 2 seconds for graceful shutdown
    Process.sleep(2_000)

    # Send SIGKILL if still running
    System.cmd("kill", ["-KILL", "-#{os_pid}"], stderr_to_stdout: true)
  catch
    _, _ -> :ok
  end

  defp drain_port(port, acc) do
    receive do
      {^port, {:data, data}} -> drain_port(port, acc <> data)
      {^port, {:exit_status, _}} -> acc
    after
      100 ->
        try do
          Port.close(port)
        catch
          _, _ -> :ok
        end

        acc
    end
  end

  # --- Search Operations ---

  @impl true
  def grep(%__MODULE__{} = env, pattern, path, options) do
    search_path = resolve_path(env, path)
    case_flag = if options[:case_insensitive], do: ["-i"], else: []
    glob_flag = if options[:glob_filter], do: ["-g", options[:glob_filter]], else: []
    max_count = options[:max_results] || 100

    args =
      ["-n", "--color=never", "--max-count=#{max_count}"] ++
        case_flag ++ glob_flag ++ [pattern, search_path]

    case System.cmd("rg", args, stderr_to_stdout: true, cd: env.working_dir) do
      {output, 0} -> {:ok, output}
      {output, 1} -> {:ok, output}
      {_output, 2} -> {:error, "Invalid regex pattern: #{pattern}"}
      {output, _} -> {:error, output}
    end
  rescue
    _e in ErlangError ->
      # ripgrep not available, fall back to grep
      fallback_grep(env, pattern, path, options)
  end

  defp fallback_grep(%__MODULE__{} = env, pattern, path, options) do
    search_path = resolve_path(env, path)
    case_flag = if options[:case_insensitive], do: ["-i"], else: []
    max_count = options[:max_results] || 100

    args = ["-rn", "--color=never"] ++ case_flag ++ ["-m", "#{max_count}", pattern, search_path]

    case System.cmd("grep", args, stderr_to_stdout: true, cd: env.working_dir) do
      {output, 0} -> {:ok, output}
      {output, 1} -> {:ok, output}
      {output, _} -> {:error, output}
    end
  end

  @impl true
  def glob(%__MODULE__{} = env, pattern, path) do
    base_path = resolve_path(env, path)
    full_pattern = Path.join(base_path, pattern)

    matches =
      Path.wildcard(full_pattern)
      |> Enum.sort_by(fn p ->
        case File.stat(p, time: :posix) do
          {:ok, %{mtime: mtime}} -> -mtime
          _ -> 0
        end
      end)

    {:ok, matches}
  end

  # --- Metadata ---

  @impl true
  def working_directory(%__MODULE__{working_dir: dir}), do: dir

  @impl true
  def platform(%__MODULE__{}), do: platform_name()

  @impl true
  def os_version(%__MODULE__{}) do
    {version, 0} = System.cmd("uname", ["-r"])
    String.trim(version)
  rescue
    _ -> "unknown"
  end

  # --- Helpers ---

  defp resolve_path(%__MODULE__{working_dir: cwd}, path) do
    if Path.type(path) == :absolute do
      path
    else
      Path.join(cwd, path)
    end
  end

  defp shell_path do
    System.find_executable("bash") || System.find_executable("sh") || "/bin/sh"
  end

  defp platform_name do
    case :os.type() do
      {:unix, :darwin} -> "darwin"
      {:unix, :linux} -> "linux"
      {:win32, _} -> "windows"
      _ -> "unknown"
    end
  end
end
