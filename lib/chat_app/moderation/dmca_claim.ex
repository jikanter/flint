defmodule ChatApp.Moderation.DmcaClaim do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(pending reviewing upheld dismissed counter_filed)

  schema "dmca_claims" do
    field :claimant_name, :string
    field :claimant_email, :string
    field :content_url, :string
    field :description, :string
    field :status, :string, default: "pending"
    field :resolution_note, :string
    field :counter_notification, :string

    belongs_to :reviewed_by, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(claim, attrs) do
    claim
    |> cast(attrs, [
      :claimant_name,
      :claimant_email,
      :content_url,
      :description,
      :status,
      :resolution_note,
      :counter_notification,
      :reviewed_by_id
    ])
    |> validate_required([:claimant_name, :claimant_email, :content_url, :description])
    |> validate_format(:claimant_email, ~r/^[^@,;\s]+@[^@,;\s]+$/)
    |> validate_inclusion(:status, @statuses)
  end

  def statuses, do: @statuses
end
