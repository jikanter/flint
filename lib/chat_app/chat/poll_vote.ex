defmodule ChatApp.Chat.PollVote do
  use Ecto.Schema
  import Ecto.Changeset

  schema "poll_votes" do
    belongs_to :poll, ChatApp.Chat.Poll
    belongs_to :poll_option, ChatApp.Chat.PollOption
    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(vote, attrs) do
    vote
    |> cast(attrs, [:poll_id, :poll_option_id, :user_id])
    |> validate_required([:poll_id, :poll_option_id, :user_id])
    |> unique_constraint([:poll_id, :poll_option_id, :user_id])
  end
end
