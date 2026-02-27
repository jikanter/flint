defmodule ChatApp.Chat.Permissions do
  @moduledoc """
  Bitfield-based permission system for server roles.
  Each permission is a power of 2, allowing bitwise OR to combine them.
  """

  import Bitwise

  @send_messages 1 <<< 0
  @manage_channels 1 <<< 1
  @manage_messages 1 <<< 2
  @manage_members 1 <<< 3
  @administrator 1 <<< 4
  @moderate 1 <<< 5

  def send_messages, do: @send_messages
  def manage_channels, do: @manage_channels
  def manage_messages, do: @manage_messages
  def manage_members, do: @manage_members
  def administrator, do: @administrator
  def moderate, do: @moderate

  @doc "All non-admin permission flags."
  def all do
    @send_messages ||| @manage_channels ||| @manage_messages ||| @manage_members |||
      @administrator ||| @moderate
  end

  @doc "Default permissions for each built-in role."
  def defaults(:owner), do: @administrator

  def defaults(:admin),
    do: @manage_channels ||| @manage_messages ||| @manage_members ||| @send_messages ||| @moderate

  def defaults(:member), do: @send_messages

  @doc "Check if a permission bitfield includes a specific flag. Administrator implies all."
  def has?(permissions, flag) when is_integer(permissions) and is_integer(flag) do
    (permissions &&& @administrator) != 0 || (permissions &&& flag) != 0
  end

  @doc """
  Computes effective permissions for a user in a channel,
  accounting for channel-level overrides.
  Falls back to role permissions when no overrides exist.
  """
  def effective_permissions(role_permissions, overrides) when is_list(overrides) do
    # Administrator bypasses all overrides
    if (role_permissions &&& @administrator) != 0 do
      role_permissions
    else
      Enum.reduce(overrides, role_permissions, fn override, perms ->
        (perms &&& bnot(override.deny)) ||| override.allow
      end)
    end
  end

  def effective_permissions(role_permissions, _overrides), do: role_permissions

  @doc "Human-readable list of permissions from a bitfield."
  def to_list(permissions) when is_integer(permissions) do
    flags = [
      {@send_messages, :send_messages},
      {@manage_channels, :manage_channels},
      {@manage_messages, :manage_messages},
      {@manage_members, :manage_members},
      {@administrator, :administrator},
      {@moderate, :moderate}
    ]

    for {bit, name} <- flags, (permissions &&& bit) != 0, do: name
  end
end
