defmodule ChatApp.Chat.ThreadRead do
  use Ecto.Schema
  import Ecto.Changeset

  schema "thread_reads" do
    field :last_read_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :parent_message, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

  def changeset(read, attrs) do
    read
    |> cast(attrs, [:last_read_at])
    |> validate_required([:last_read_at])
    |> unique_constraint([:user_id, :parent_message_id])
  end
end
