defmodule ChatApp.Moderation.Appeal do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(pending upheld overturned reduced)

  schema "appeals" do
    field :reason, :string
    field :status, :string, default: "pending"
    field :resolution_note, :string

    belongs_to :ban, ChatApp.Chat.Ban
    belongs_to :user, ChatApp.Accounts.User
    belongs_to :reviewer, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(appeal, attrs) do
    appeal
    |> cast(attrs, [:reason, :status, :resolution_note, :ban_id, :user_id, :reviewer_id])
    |> validate_required([:reason, :ban_id, :user_id])
    |> validate_inclusion(:status, @statuses)
  end

  def statuses, do: @statuses
end
