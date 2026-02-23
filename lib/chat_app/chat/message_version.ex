defmodule ChatApp.Chat.MessageVersion do
  use Ecto.Schema
  import Ecto.Changeset

  schema "message_versions" do
    field :content, :string
    field :edited_at, :utc_datetime

    belongs_to :message, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

  def changeset(version, attrs) do
    version
    |> cast(attrs, [:content, :edited_at, :message_id])
    |> validate_required([:content, :edited_at, :message_id])
  end
end
