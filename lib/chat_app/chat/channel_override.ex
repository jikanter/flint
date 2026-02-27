defmodule ChatApp.Chat.ChannelOverride do
  @moduledoc """
  Per-channel permission overrides for roles or individual users.
  Exactly one of role_id or user_id must be set (enforced by DB constraint).
  `allow` and `deny` are permission bitfields — applied as:
    effective = (role_perms & ~deny) | allow
  """
  use Ecto.Schema
  import Ecto.Changeset

  schema "channel_overrides" do
    field :allow, :integer, default: 0
    field :deny, :integer, default: 0

    belongs_to :channel, ChatApp.Chat.Channel
    belongs_to :role, ChatApp.Chat.Role
    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(override, attrs) do
    override
    |> cast(attrs, [:allow, :deny, :channel_id, :role_id, :user_id])
    |> validate_required([:channel_id])
    |> check_constraint(:role_id,
      name: :role_or_user_required,
      message: "exactly one of role or user must be set"
    )
  end
end
