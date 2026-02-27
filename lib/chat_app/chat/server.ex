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

    # Verification, vanity & moderation
    field :verification_level, :integer, default: 0
    field :vanity_slug, :string
    field :moderation_sensitivity, :float, default: 0.7

    # Boosting
    field :boost_count, :integer, default: 0

    # Community onboarding
    field :welcome_config, :map, default: %{}
    field :rules_text, :string
    field :onboarding_config, :map, default: %{}

    belongs_to :owner, ChatApp.Accounts.User
    has_many :memberships, ChatApp.Chat.Membership
    has_many :channels, ChatApp.Chat.Channel
    has_many :members, through: [:memberships, :user]
    has_many :boosts, ChatApp.Chat.ServerBoost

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
      :onboarding_config,
      :verification_level,
      :vanity_slug,
      :moderation_sensitivity
    ])
    |> validate_required([:name])
    |> validate_length(:name, min: 1, max: 100)
    |> validate_length(:description, max: 500)
    |> validate_inclusion(:category, @categories)
    |> validate_inclusion(:verification_level, 0..4)
    |> validate_format(:vanity_slug, ~r/^[a-z0-9-]+$/,
      message: "only lowercase letters, numbers, and hyphens"
    )
    |> validate_length(:vanity_slug, min: 3, max: 32)
    |> unique_constraint(:vanity_slug)
    |> validate_number(:moderation_sensitivity,
      greater_than_or_equal_to: 0.0,
      less_than_or_equal_to: 1.0
    )
  end

  def categories, do: @categories
end
