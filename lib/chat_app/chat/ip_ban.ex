defmodule ChatApp.Chat.IpBan do
  use Ecto.Schema
  import Ecto.Changeset

  schema "ip_bans" do
    field :ip_address, :string
    field :reason, :string

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :banned_by, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(ip_ban, attrs) do
    ip_ban
    |> cast(attrs, [:ip_address, :reason])
    |> validate_required([:ip_address])
    |> validate_format(:ip_address, ~r/^[\d.:a-fA-F]+$/, message: "invalid IP address format")
    |> unique_constraint([:server_id, :ip_address])
  end
end
