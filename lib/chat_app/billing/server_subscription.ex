defmodule ChatApp.Billing.ServerSubscription do
  use Ecto.Schema
  import Ecto.Changeset

  schema "server_subscriptions" do
    field :stripe_subscription_id, :string
    field :status, :string, default: "active"
    field :current_period_end, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :server, ChatApp.Chat.Server
    belongs_to :creator_tier, ChatApp.Billing.CreatorTier

    timestamps(type: :utc_datetime)
  end

  def changeset(subscription, attrs) do
    subscription
    |> cast(attrs, [
      :user_id,
      :server_id,
      :creator_tier_id,
      :stripe_subscription_id,
      :status,
      :current_period_end
    ])
    |> validate_required([:user_id, :server_id, :status])
    |> unique_constraint([:user_id, :server_id])
    |> foreign_key_constraint(:user_id)
    |> foreign_key_constraint(:server_id)
  end
end
