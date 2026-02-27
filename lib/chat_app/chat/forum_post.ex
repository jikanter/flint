defmodule ChatApp.Chat.ForumPost do
  use Ecto.Schema
  import Ecto.Changeset

  schema "forum_posts" do
    field :title, :string
    field :pinned, :boolean, default: false
    field :locked, :boolean, default: false

    belongs_to :channel, ChatApp.Chat.Channel
    belongs_to :user, ChatApp.Accounts.User
    has_many :messages, ChatApp.Chat.Message

    timestamps(type: :utc_datetime)
  end

  def changeset(post, attrs) do
    post
    |> cast(attrs, [:title, :pinned, :locked])
    |> validate_required([:title])
    |> validate_length(:title, max: 200)
  end
end
