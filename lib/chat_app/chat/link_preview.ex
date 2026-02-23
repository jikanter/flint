defmodule ChatApp.Chat.LinkPreview do
  use Ecto.Schema
  import Ecto.Changeset

  schema "link_previews" do
    field :url, :string
    field :title, :string
    field :description, :string
    field :image_url, :string

    belongs_to :message, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

  def changeset(preview, attrs) do
    preview
    |> cast(attrs, [:url, :title, :description, :image_url, :message_id])
    |> validate_required([:url, :message_id])
    |> unique_constraint([:message_id, :url])
  end
end
