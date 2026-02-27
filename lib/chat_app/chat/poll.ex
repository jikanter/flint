defmodule ChatApp.Chat.Poll do
  use Ecto.Schema
  import Ecto.Changeset

  schema "polls" do
    field :question, :string
    field :multiple_choice, :boolean, default: false
    field :expires_at, :utc_datetime

    belongs_to :message, ChatApp.Chat.Message
    has_many :options, ChatApp.Chat.PollOption
    has_many :votes, ChatApp.Chat.PollVote

    timestamps(type: :utc_datetime)
  end

  def changeset(poll, attrs) do
    poll
    |> cast(attrs, [:question, :multiple_choice, :expires_at])
    |> validate_required([:question])
    |> validate_length(:question, max: 500)
  end
end
