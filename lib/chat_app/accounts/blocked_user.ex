defmodule ChatApp.Accounts.BlockedUser do
  use Ecto.Schema
  import Ecto.Changeset

  schema "blocked_users" do
    belongs_to :blocker, ChatApp.Accounts.User
    belongs_to :blocked, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(blocked_user, attrs) do
    blocked_user
    |> cast(attrs, [:blocker_id, :blocked_id])
    |> validate_required([:blocker_id, :blocked_id])
    |> unique_constraint([:blocker_id, :blocked_id])
  end
end
