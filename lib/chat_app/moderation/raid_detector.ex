defmodule ChatApp.Moderation.RaidDetector do
  @moduledoc """
  GenServer that tracks join rates per server to detect raids.
  Uses ETS for fast read/write of join timestamps.
  Threshold: 10 joins within 60 seconds triggers raid mode.
  """

  use GenServer

  @join_threshold 10
  @window_seconds 60
  @cleanup_interval :timer.minutes(5)

  ## Client API

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Record a join for a server. Returns true if the join threshold
  has been hit (raid detected), false otherwise.
  """
  def record_join(server_id) do
    GenServer.call(__MODULE__, {:record_join, server_id})
  end

  @doc "Get the current join count for a server within the window."
  def join_count(server_id) do
    GenServer.call(__MODULE__, {:join_count, server_id})
  end

  @doc "Reset join tracking for a server."
  def reset(server_id) do
    GenServer.cast(__MODULE__, {:reset, server_id})
  end

  ## Server Callbacks

  @impl true
  def init(_opts) do
    table = :ets.new(:raid_detector_joins, [:set, :private])
    schedule_cleanup()
    {:ok, %{table: table}}
  end

  @impl true
  def handle_call({:record_join, server_id}, _from, %{table: table} = state) do
    now = System.system_time(:second)
    cutoff = now - @window_seconds

    # Get existing timestamps, filter expired
    timestamps =
      case :ets.lookup(table, server_id) do
        [{^server_id, ts}] -> Enum.filter(ts, &(&1 > cutoff))
        [] -> []
      end

    # Add the new join
    timestamps = [now | timestamps]
    :ets.insert(table, {server_id, timestamps})

    raid_detected = length(timestamps) >= @join_threshold
    {:reply, raid_detected, state}
  end

  @impl true
  def handle_call({:join_count, server_id}, _from, %{table: table} = state) do
    now = System.system_time(:second)
    cutoff = now - @window_seconds

    count =
      case :ets.lookup(table, server_id) do
        [{^server_id, ts}] -> Enum.count(ts, &(&1 > cutoff))
        [] -> 0
      end

    {:reply, count, state}
  end

  @impl true
  def handle_cast({:reset, server_id}, %{table: table} = state) do
    :ets.delete(table, server_id)
    {:noreply, state}
  end

  @impl true
  def handle_info(:cleanup, %{table: table} = state) do
    now = System.system_time(:second)
    cutoff = now - @window_seconds

    # Clean up expired entries
    :ets.foldl(
      fn {server_id, timestamps}, _acc ->
        filtered = Enum.filter(timestamps, &(&1 > cutoff))

        if filtered == [] do
          :ets.delete(table, server_id)
        else
          :ets.insert(table, {server_id, filtered})
        end

        :ok
      end,
      :ok,
      table
    )

    schedule_cleanup()
    {:noreply, state}
  end

  defp schedule_cleanup do
    Process.send_after(self(), :cleanup, @cleanup_interval)
  end
end
