defmodule ChatAppWeb.OnboardingLiveTest do
  use ChatApp.DataCase, async: true

  import ChatApp.AccountsFixtures

  describe "onboarding redirect logic" do
    test "new user has onboarding_completed false by default" do
      user = unconfirmed_user_fixture()
      assert user.onboarding_completed == false
    end

    test "user_fixture creates user with onboarding completed" do
      user = user_fixture()
      assert user.onboarding_completed == true
    end

    test "onboarding can be completed" do
      user = unconfirmed_user_fixture()
      refute user.onboarding_completed

      {:ok, updated} =
        user
        |> Ecto.Changeset.change(%{onboarding_completed: true})
        |> ChatApp.Repo.update()

      assert updated.onboarding_completed
    end
  end
end
