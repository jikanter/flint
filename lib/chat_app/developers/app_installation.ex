defmodule ChatApp.Developers.AppInstallation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "app_installations" do
    belongs_to :app_listing, ChatApp.Developers.AppListing
    belongs_to :server, ChatApp.Chat.Server
    belongs_to :installed_by, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(installation, attrs) do
    installation
    |> cast(attrs, [])
    |> unique_constraint([:app_listing_id, :server_id])
  end
end
