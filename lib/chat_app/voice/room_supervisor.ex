defmodule ChatApp.Voice.RoomSupervisor do
  @moduledoc """
  DynamicSupervisor for voice rooms. Starts/stops Room GenServers on demand.
  Uses a Registry to look up rooms by channel_id.
  """

  alias ChatApp.Voice.Room

  def start_link(_opts) do
    DynamicSupervisor.start_link(strategy: :one_for_one, name: __MODULE__)
  end

  def child_spec(opts) do
    %{
      id: __MODULE__,
      start: {__MODULE__, :start_link, [opts]},
      type: :supervisor
    }
  end

  @doc """
  Gets an existing room for the channel, or starts a new one.
  Uses Registry for lookup. Falls back to starting under the given supervisor.
  """
  def get_or_start_room(channel_id, supervisor \\ __MODULE__) do
    case Registry.lookup(ChatApp.Voice.RoomRegistry, channel_id) do
      [{pid, _}] ->
        if Process.alive?(pid), do: {:ok, pid}, else: start_room(channel_id, supervisor)

      [] ->
        start_room(channel_id, supervisor)
    end
  end

  @doc """
  Stops a room for the given channel.
  """
  def stop_room(channel_id) do
    case Registry.lookup(ChatApp.Voice.RoomRegistry, channel_id) do
      [{pid, _}] -> DynamicSupervisor.terminate_child(__MODULE__, pid)
      [] -> :ok
    end
  end

  defp start_room(channel_id, supervisor) do
    spec = {Room, %{channel_id: channel_id, registry_key: channel_id}}
    DynamicSupervisor.start_child(supervisor, spec)
  end
end
