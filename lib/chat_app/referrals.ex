defmodule ChatApp.Referrals do
  @moduledoc """
  Referral system for user acquisition and rewards.
  """
  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Accounts.User
  alias ChatApp.Referrals.ReferralReward

  @doc """
  Generates a unique referral code for a user if they don't have one.
  """
  def generate_referral_code(%User{} = user) do
    if user.referral_code do
      {:ok, user}
    else
      code = :crypto.strong_rand_bytes(6) |> Base.url_encode64(padding: false)

      user
      |> Ecto.Changeset.change(%{referral_code: code})
      |> Repo.update()
    end
  end

  @doc """
  Gets a user by referral code.
  """
  def get_user_by_referral_code(code) do
    Repo.get_by(User, referral_code: code)
  end

  @doc """
  Processes a referral reward when a referred user completes a qualifying action.
  """
  def process_referral_reward(%User{referred_by_id: nil}), do: {:ok, :no_referrer}

  def process_referral_reward(%User{} = referred_user) do
    # Check if reward already exists
    existing =
      Repo.get_by(ReferralReward, referred_id: referred_user.id)

    if existing do
      {:ok, :already_rewarded}
    else
      %ReferralReward{}
      |> ReferralReward.changeset(%{
        referrer_id: referred_user.referred_by_id,
        referred_id: referred_user.id,
        reward_type: "signup",
        status: "granted",
        granted_at: DateTime.utc_now(:second)
      })
      |> Repo.insert()
    end
  end

  @doc """
  Returns referral statistics for a user.
  """
  def referral_stats(user_id) do
    total_referred =
      Repo.aggregate(
        from(u in User, where: u.referred_by_id == ^user_id),
        :count
      )

    rewards_count =
      Repo.aggregate(
        from(r in ReferralReward, where: r.referrer_id == ^user_id and r.status == "granted"),
        :count
      )

    %{total_referred: total_referred, rewards_earned: rewards_count}
  end
end
