defmodule ChatApp.Voice.Stage do
  @moduledoc """
  Stage channel logic — manages speakers/audience for "stage" type voice channels.
  Stage mode restricts who can speak (only approved speakers).
  """

  def initial_state do
    %{
      stage_mode: false,
      speakers: MapSet.new(),
      raise_hand: MapSet.new()
    }
  end

  def enable_stage(state, moderator_id) do
    %{state | stage_mode: true, speakers: MapSet.new([moderator_id])}
  end

  def disable_stage(state) do
    %{state | stage_mode: false, speakers: MapSet.new(), raise_hand: MapSet.new()}
  end

  def add_speaker(state, user_id) do
    %{
      state
      | speakers: MapSet.put(state.speakers, user_id),
        raise_hand: MapSet.delete(state.raise_hand, user_id)
    }
  end

  def remove_speaker(state, user_id) do
    %{state | speakers: MapSet.delete(state.speakers, user_id)}
  end

  def raise_hand(state, user_id) do
    %{state | raise_hand: MapSet.put(state.raise_hand, user_id)}
  end

  def lower_hand(state, user_id) do
    %{state | raise_hand: MapSet.delete(state.raise_hand, user_id)}
  end

  def can_speak?(state, user_id) do
    !state.stage_mode || MapSet.member?(state.speakers, user_id)
  end
end
