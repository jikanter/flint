defmodule ChatApp.Moderation.Timeout do
  use Ecto.Schema
  import Ecto.Changeset

  schema "timeouts" do
    field :reason, :string
    field :expires_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :server, ChatApp.Chat.Server
    belongs_to :moderator, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(timeout, attrs) do
    timeout
    |> cast(attrs, [:reason, :expires_at, :user_id, :server_id, :moderator_id])
    |> validate_required([:expires_at, :user_id, :server_id])
  end
end
