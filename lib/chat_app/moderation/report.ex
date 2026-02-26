defmodule ChatApp.Moderation.Report do
  use Ecto.Schema
  import Ecto.Changeset

  schema "reports" do
    field :reason, :string
    field :description, :string
    field :status, :string, default: "pending"
    field :resolution_note, :string

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :reporter, ChatApp.Accounts.User
    belongs_to :reported_user, ChatApp.Accounts.User
    belongs_to :message, ChatApp.Chat.Message
    belongs_to :reviewer, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(report, attrs) do
    report
    |> cast(attrs, [
      :reason,
      :description,
      :status,
      :resolution_note,
      :server_id,
      :reporter_id,
      :reported_user_id,
      :message_id,
      :reviewer_id
    ])
    |> validate_required([:reason, :server_id, :reporter_id, :reported_user_id])
    |> validate_inclusion(:status, ~w(pending resolved dismissed))
    |> validate_inclusion(:reason, ~w(spam harassment nsfw threats other))
  end
end
