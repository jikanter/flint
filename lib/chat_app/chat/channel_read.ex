defmodule ChatApp.Chat.ChannelRead do
  use Ecto.Schema
  import Ecto.Changeset

  schema "channel_reads" do
    field :last_read_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :channel, ChatApp.Chat.Channel

    timestamps(type: :utc_datetime)
  end

  def changeset(channel_read, attrs) do
    channel_read
    |> cast(attrs, [:last_read_at])
    |> validate_required([:last_read_at])
  end
end
