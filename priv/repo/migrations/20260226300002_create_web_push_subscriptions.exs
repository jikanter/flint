defmodule ChatApp.Repo.Migrations.CreateWebPushSubscriptions do
  use Ecto.Migration

  def change do
    create table(:web_push_subscriptions) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :endpoint, :text, null: false
      add :p256dh, :string, null: false
      add :auth, :string, null: false
      add :user_agent, :string

      timestamps(type: :utc_datetime)
    end

    create unique_index(:web_push_subscriptions, [:endpoint])
    create index(:web_push_subscriptions, [:user_id])
  end
end
