defmodule ChatApp.Accounts.ConnectedAccount do
  use Ecto.Schema
  import Ecto.Changeset

  @providers ~w(github discord twitch youtube spotify)

  schema "connected_accounts" do
    field :provider, :string
    field :provider_uid, :string
    field :provider_username, :string
    field :access_token, :string, redact: true
    field :refresh_token, :string, redact: true
    field :token_expires_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(account, attrs) do
    account
    |> cast(attrs, [
      :provider,
      :provider_uid,
      :provider_username,
      :access_token,
      :refresh_token,
      :token_expires_at,
      :user_id
    ])
    |> validate_required([:provider, :provider_uid, :user_id])
    |> validate_inclusion(:provider, @providers)
    |> unique_constraint([:provider, :user_id])
    |> unique_constraint([:provider, :provider_uid])
  end

  def providers, do: @providers
end
