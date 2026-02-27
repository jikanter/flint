defmodule ChatApp.Developers.AppListing do
  use Ecto.Schema
  import Ecto.Changeset

  schema "app_listings" do
    field :name, :string
    field :description, :string
    field :short_description, :string
    field :icon_url, :string
    field :category, :string
    field :verified, :boolean, default: false
    field :install_count, :integer, default: 0

    belongs_to :bot, ChatApp.Accounts.User
    belongs_to :owner, ChatApp.Accounts.User
    has_many :installations, ChatApp.Developers.AppInstallation

    timestamps(type: :utc_datetime)
  end

  @valid_categories ~w(moderation fun utility music social productivity)

  def changeset(listing, attrs) do
    listing
    |> cast(attrs, [:name, :description, :short_description, :icon_url, :category])
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 50)
    |> validate_length(:short_description, max: 100)
    |> validate_length(:description, max: 2000)
    |> validate_inclusion(:category, @valid_categories)
    |> unique_constraint(:bot_id)
  end
end
