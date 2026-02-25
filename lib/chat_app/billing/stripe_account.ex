defmodule ChatApp.Billing.StripeAccount do
  @moduledoc """
  Schema for storing Stripe Connect account information for creators.

  Each creator who wants to receive payments must complete Stripe's
  onboarding process, which creates an Express connected account.
  """

  use Ecto.Schema
  import Ecto.Changeset

  alias ChatApp.Accounts.User

  schema "stripe_accounts" do
    field :stripe_account_id, :string
    field :charges_enabled, :boolean, default: false
    field :payouts_enabled, :boolean, default: false
    field :onboarding_complete, :boolean, default: false

    belongs_to :user, User

    timestamps(type: :utc_datetime)
  end

  @doc """
  Changeset for creating or updating a Stripe account record.
  """
  def changeset(stripe_account, attrs) do
    stripe_account
    |> cast(attrs, [
      :user_id,
      :stripe_account_id,
      :charges_enabled,
      :payouts_enabled,
      :onboarding_complete
    ])
    |> validate_required([:user_id, :stripe_account_id])
    |> unique_constraint(:user_id)
    |> unique_constraint(:stripe_account_id)
    |> foreign_key_constraint(:user_id)
  end
end
