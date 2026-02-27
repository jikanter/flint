defmodule ChatApp.Chat.ServerBoost do
  use Ecto.Schema
  import Ecto.Changeset

  schema "server_boosts" do
    belongs_to :server, ChatApp.Chat.Server
    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(boost, attrs) do
    boost
    |> cast(attrs, [])
    |> unique_constraint([:server_id, :user_id])
  end
end
