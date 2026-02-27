defmodule ChatApp.Chat.Message do
  use Ecto.Schema
  import Ecto.Changeset

  schema "messages" do
    field :content, :string
    field :edited_at, :utc_datetime
    field :attachment_url, :string
    field :attachment_filename, :string
    field :attachment_content_type, :string
    field :pinned_at, :utc_datetime
    field :components, {:array, :map}, default: []

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :pinned_by, ChatApp.Accounts.User
    belongs_to :channel, ChatApp.Chat.Channel
    belongs_to :conversation, ChatApp.Chat.Conversation
    belongs_to :forum_post, ChatApp.Chat.ForumPost
    belongs_to :sticker, ChatApp.Chat.Sticker
    belongs_to :reply_to, ChatApp.Chat.Message
    has_many :replies, ChatApp.Chat.Message, foreign_key: :reply_to_id
    has_one :poll, ChatApp.Chat.Poll
    has_many :reactions, ChatApp.Chat.Reaction
    has_many :link_previews, ChatApp.Chat.LinkPreview

    timestamps(type: :utc_datetime)
  end

  def changeset(message, attrs) do
    message
    |> cast(attrs, [
      :content,
      :attachment_url,
      :attachment_filename,
      :attachment_content_type,
      :reply_to_id,
      :components
    ])
    |> validate_content_or_attachment()
    |> validate_length(:content, max: 4000)
  end

  defp validate_content_or_attachment(changeset) do
    content = get_field(changeset, :content)
    attachment = get_field(changeset, :attachment_url)

    if (content == nil || content == "") && (attachment == nil || attachment == "") do
      add_error(changeset, :content, "message must have content or an attachment")
    else
      changeset
    end
  end

  def image?(message) do
    message.attachment_content_type &&
      String.starts_with?(message.attachment_content_type, "image/")
  end
end
