defmodule ChatApp.Chat.Event do
  use Ecto.Schema
  import Ecto.Changeset

  schema "events" do
    field :title, :string
    field :description, :string
    field :start_time, :utc_datetime
    field :end_time, :utc_datetime
    field :location, :string
    field :image_url, :string

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :channel, ChatApp.Chat.Channel
    belongs_to :created_by, ChatApp.Accounts.User
    has_many :rsvps, ChatApp.Chat.EventRsvp

    timestamps(type: :utc_datetime)
  end

  def changeset(event, attrs) do
    event
    |> cast(attrs, [
      :title,
      :description,
      :start_time,
      :end_time,
      :location,
      :image_url,
      :channel_id
    ])
    |> validate_required([:title, :start_time])
    |> validate_length(:title, max: 200)
    |> validate_length(:location, max: 200)
  end
end
