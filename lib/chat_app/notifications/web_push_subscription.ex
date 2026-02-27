defmodule ChatApp.Notifications.WebPushSubscription do
  use Ecto.Schema
  import Ecto.Changeset

  schema "web_push_subscriptions" do
    field :endpoint, :string
    field :p256dh, :string
    field :auth, :string
    field :user_agent, :string

    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(subscription, attrs) do
    subscription
    |> cast(attrs, [:user_id, :endpoint, :p256dh, :auth, :user_agent])
    |> validate_required([:user_id, :endpoint, :p256dh, :auth])
    |> unique_constraint(:endpoint)
    |> foreign_key_constraint(:user_id)
  end
end
