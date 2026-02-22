defmodule ChatApp.Chat.Server do
  use Ecto.Schema
  import Ecto.Changeset

  schema "servers" do
    field :name, :string
    field :icon_url, :string
    field :invite_code, :string

    belongs_to :owner, ChatApp.Accounts.User
    has_many :memberships, ChatApp.Chat.Membership
    has_many :channels, ChatApp.Chat.Channel
    has_many :members, through: [:memberships, :user]

    timestamps(type: :utc_datetime)
  end

  def changeset(server, attrs) do
    server
    |> cast(attrs, [:name, :icon_url])
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 100)
  end
end
