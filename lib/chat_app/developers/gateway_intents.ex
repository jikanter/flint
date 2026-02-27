defmodule ChatApp.Developers.GatewayIntents do
  @moduledoc """
  Bitmask module for gateway event intents.
  Clients specify which event categories they want to receive.
  """

  import Bitwise

  @guilds 1 <<< 0
  @members 1 <<< 1
  @messages 1 <<< 2
  @reactions 1 <<< 3
  @presence 1 <<< 4
  @typing 1 <<< 5
  @voice 1 <<< 6

  def guilds, do: @guilds
  def members, do: @members
  def messages, do: @messages
  def reactions, do: @reactions
  def presence, do: @presence
  def typing, do: @typing
  def voice, do: @voice

  def all do
    @guilds ||| @members ||| @messages ||| @reactions ||| @presence ||| @typing ||| @voice
  end

  def has?(intents, flag) when is_integer(intents) and is_integer(flag) do
    (intents &&& flag) != 0
  end

  @doc """
  Returns the intent flag for a given event type string.
  """
  def intent_for_event("MESSAGE_CREATE"), do: @messages
  def intent_for_event("MESSAGE_UPDATE"), do: @messages
  def intent_for_event("MESSAGE_DELETE"), do: @messages
  def intent_for_event("MEMBER_JOIN"), do: @members
  def intent_for_event("MEMBER_LEAVE"), do: @members
  def intent_for_event("MEMBER_UPDATE"), do: @members
  def intent_for_event("PRESENCE_UPDATE"), do: @presence
  def intent_for_event("TYPING_START"), do: @typing
  def intent_for_event("REACTION_ADD"), do: @reactions
  def intent_for_event("REACTION_REMOVE"), do: @reactions
  def intent_for_event("CHANNEL_CREATE"), do: @guilds
  def intent_for_event("CHANNEL_UPDATE"), do: @guilds
  def intent_for_event("CHANNEL_DELETE"), do: @guilds
  def intent_for_event("VOICE_STATE_UPDATE"), do: @voice
  def intent_for_event("INTERACTION_CREATE"), do: @messages
  def intent_for_event(_), do: 0

  def to_list(intents) when is_integer(intents) do
    flags = [
      {@guilds, :guilds},
      {@members, :members},
      {@messages, :messages},
      {@reactions, :reactions},
      {@presence, :presence},
      {@typing, :typing},
      {@voice, :voice}
    ]

    for {bit, name} <- flags, (intents &&& bit) != 0, do: name
  end
end
