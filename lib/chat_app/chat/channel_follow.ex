defmodule ChatApp.Chat.ChannelFollow do
  use Ecto.Schema
  import Ecto.Changeset

  schema "channel_follows" do
    belongs_to :channel, ChatApp.Chat.Channel
    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(follow, attrs) do
    follow
    |> cast(attrs, [:channel_id, :user_id])
    |> validate_required([:channel_id, :user_id])
    |> unique_constraint([:channel_id, :user_id])
  end
end
