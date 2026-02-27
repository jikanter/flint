defmodule ChatApp.Chat.EventRsvp do
  use Ecto.Schema
  import Ecto.Changeset

  schema "event_rsvps" do
    field :status, :string

    belongs_to :event, ChatApp.Chat.Event
    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(rsvp, attrs) do
    rsvp
    |> cast(attrs, [:status, :event_id, :user_id])
    |> validate_required([:status, :event_id, :user_id])
    |> validate_inclusion(:status, ~w(going maybe not_going))
    |> unique_constraint([:event_id, :user_id])
  end
end
