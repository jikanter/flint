defmodule ChatApp.Chat.PollOption do
  use Ecto.Schema
  import Ecto.Changeset

  schema "poll_options" do
    field :text, :string
    field :position, :integer, default: 0

    belongs_to :poll, ChatApp.Chat.Poll
    has_many :votes, ChatApp.Chat.PollVote

    timestamps(type: :utc_datetime)
  end

  def changeset(option, attrs) do
    option
    |> cast(attrs, [:text, :position])
    |> validate_required([:text])
    |> validate_length(:text, max: 200)
  end
end
