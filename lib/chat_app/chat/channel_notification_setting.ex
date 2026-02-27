defmodule ChatApp.Chat.ChannelNotificationSetting do
  use Ecto.Schema
  import Ecto.Changeset

  schema "channel_notification_settings" do
    field :level, :string, default: "all"

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :channel, ChatApp.Chat.Channel

    timestamps(type: :utc_datetime)
  end

  def changeset(setting, attrs) do
    setting
    |> cast(attrs, [:level])
    |> validate_required([:level])
    |> validate_inclusion(:level, ~w(all mentions none))
    |> unique_constraint([:user_id, :channel_id])
  end
end
