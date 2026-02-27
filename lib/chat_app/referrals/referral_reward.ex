defmodule ChatApp.Referrals.ReferralReward do
  use Ecto.Schema
  import Ecto.Changeset

  schema "referral_rewards" do
    field :reward_type, :string
    field :status, :string, default: "pending"
    field :granted_at, :utc_datetime

    belongs_to :referrer, ChatApp.Accounts.User
    belongs_to :referred, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(reward, attrs) do
    reward
    |> cast(attrs, [:referrer_id, :referred_id, :reward_type, :status, :granted_at])
    |> validate_required([:referrer_id, :referred_id, :reward_type])
    |> unique_constraint(:referred_id)
    |> foreign_key_constraint(:referrer_id)
    |> foreign_key_constraint(:referred_id)
  end
end
