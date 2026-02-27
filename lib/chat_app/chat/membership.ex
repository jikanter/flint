defmodule ChatApp.Chat.Membership do
  use Ecto.Schema
  import Ecto.Changeset

  schema "memberships" do
    belongs_to :user, ChatApp.Accounts.User
    belongs_to :server, ChatApp.Chat.Server
    belongs_to :role, ChatApp.Chat.Role
    belongs_to :invited_by, ChatApp.Accounts.User
    field :invite_source, :string

    timestamps(type: :utc_datetime)
  end

  def changeset(membership, attrs) do
    membership
    |> cast(attrs, [:role_id, :invited_by_id, :invite_source])
    |> validate_required([:role_id])
    |> validate_inclusion(:invite_source, ~w(link direct discovery))
  end
end
