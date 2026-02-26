defmodule ChatApp.Notifications.DeviceToken do
  use Ecto.Schema
  import Ecto.Changeset

  schema "device_tokens" do
    field :token, :string
    field :platform, :string
    field :device_id, :string
    field :last_seen_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(device_token, attrs) do
    device_token
    |> cast(attrs, [:token, :platform, :device_id, :user_id, :last_seen_at])
    |> validate_required([:token, :platform, :user_id])
    |> validate_inclusion(:platform, ["apns", "fcm"])
    |> unique_constraint(:token)
    |> foreign_key_constraint(:user_id)
  end
end
