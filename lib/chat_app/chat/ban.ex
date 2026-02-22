defmodule ChatApp.Chat.Ban do
  use Ecto.Schema
  import Ecto.Changeset

  schema "bans" do
    field :reason, :string

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :server, ChatApp.Chat.Server
    belongs_to :banned_by, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(ban, attrs) do
    ban
    |> cast(attrs, [:reason])
  end
end
