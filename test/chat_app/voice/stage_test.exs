defmodule ChatApp.Voice.StageTest do
  use ExUnit.Case, async: true

  alias ChatApp.Voice.Stage

  describe "initial_state/0" do
    test "returns stage mode disabled with empty sets" do
      state = Stage.initial_state()
      assert state.stage_mode == false
      assert state.speakers == MapSet.new()
      assert state.raise_hand == MapSet.new()
    end
  end

  describe "enable_stage/2" do
    test "enables stage mode with moderator as speaker" do
      state = Stage.initial_state() |> Stage.enable_stage(1)
      assert state.stage_mode == true
      assert MapSet.member?(state.speakers, 1)
    end
  end

  describe "disable_stage/1" do
    test "disables stage mode and clears all speakers and hands" do
      state =
        Stage.initial_state()
        |> Stage.enable_stage(1)
        |> Stage.add_speaker(2)
        |> Stage.raise_hand(3)
        |> Stage.disable_stage()

      assert state.stage_mode == false
      assert state.speakers == MapSet.new()
      assert state.raise_hand == MapSet.new()
    end
  end

  describe "add_speaker/2" do
    test "adds user to speakers and removes from raise_hand" do
      state =
        Stage.initial_state()
        |> Stage.enable_stage(1)
        |> Stage.raise_hand(2)
        |> Stage.add_speaker(2)

      assert MapSet.member?(state.speakers, 2)
      refute MapSet.member?(state.raise_hand, 2)
    end
  end

  describe "remove_speaker/2" do
    test "removes user from speakers" do
      state =
        Stage.initial_state()
        |> Stage.enable_stage(1)
        |> Stage.add_speaker(2)
        |> Stage.remove_speaker(2)

      refute MapSet.member?(state.speakers, 2)
    end
  end

  describe "raise_hand/2" do
    test "adds user to raise_hand set" do
      state = Stage.initial_state() |> Stage.enable_stage(1) |> Stage.raise_hand(2)
      assert MapSet.member?(state.raise_hand, 2)
    end
  end

  describe "lower_hand/2" do
    test "removes user from raise_hand set" do
      state =
        Stage.initial_state()
        |> Stage.enable_stage(1)
        |> Stage.raise_hand(2)
        |> Stage.lower_hand(2)

      refute MapSet.member?(state.raise_hand, 2)
    end
  end

  describe "can_speak?/2" do
    test "anyone can speak when stage mode is off" do
      state = Stage.initial_state()
      assert Stage.can_speak?(state, 999)
    end

    test "only speakers can speak when stage mode is on" do
      state = Stage.initial_state() |> Stage.enable_stage(1)
      assert Stage.can_speak?(state, 1)
      refute Stage.can_speak?(state, 2)
    end

    test "added speakers can speak" do
      state = Stage.initial_state() |> Stage.enable_stage(1) |> Stage.add_speaker(2)
      assert Stage.can_speak?(state, 2)
    end
  end
end
