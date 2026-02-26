defmodule ChatApp.Moderation.AuditLog do
  use Ecto.Schema
  import Ecto.Changeset

  schema "audit_logs" do
    field :action, :string
    field :target_type, :string
    field :target_id, :integer
    field :metadata, :map, default: %{}

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :actor, ChatApp.Accounts.User

    timestamps(updated_at: false, type: :utc_datetime)
  end

  def changeset(audit_log, attrs) do
    audit_log
    |> cast(attrs, [:action, :target_type, :target_id, :metadata, :server_id, :actor_id])
    |> validate_required([:action, :server_id])
  end
end
