defmodule ChatApp.Chat.Server do
  use Ecto.Schema
  import Ecto.Changeset

  schema "servers" do
    field :name, :string
    field :icon_url, :string
    field :invite_code, :string
    field :anti_raid_enabled, :boolean, default: false
    field :raid_mode_active, :boolean, default: false

    # Discovery fields
    field :discoverable, :boolean, default: false
    field :category, :string
    field :description, :string
    field :member_count, :integer, default: 0
    field :banner_url, :string

    # Community onboarding
    field :welcome_config, :map, default: %{}
    field :rules_text, :string
    field :onboarding_config, :map, default: %{}

    belongs_to :owner, ChatApp.Accounts.User
    has_many :memberships, ChatApp.Chat.Membership
    has_many :channels, ChatApp.Chat.Channel
    has_many :members, through: [:memberships, :user]

    timestamps(type: :utc_datetime)
  end

  @categories ~w(gaming music art education technology science community other)

  def changeset(server, attrs) do
    server
    |> cast(attrs, [
      :name,
      :icon_url,
      :anti_raid_enabled,
      :raid_mode_active,
      :discoverable,
      :category,
      :description,
      :banner_url,
      :welcome_config,
      :rules_text,
      :onboarding_config
    ])
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 100)
    |> validate_length(:description, max: 500)
    |> validate_inclusion(:category, @categories)
  end

  def categories, do: @categories
end
