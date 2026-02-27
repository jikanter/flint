defmodule ChatApp.Accounts.OAuth do
  @moduledoc """
  OAuth provider configuration and token exchange helpers.
  """

  alias ChatApp.Repo
  alias ChatApp.Accounts.ConnectedAccount

  import Ecto.Query

  def list_connected_accounts(user_id) do
    from(ca in ConnectedAccount,
      where: ca.user_id == ^user_id,
      order_by: [asc: ca.provider]
    )
    |> Repo.all()
  end

  def get_connected_account(user_id, provider) do
    Repo.get_by(ConnectedAccount, user_id: user_id, provider: provider)
  end

  def connect_account(user_id, attrs) do
    %ConnectedAccount{}
    |> ConnectedAccount.changeset(Map.put(attrs, :user_id, user_id))
    |> Repo.insert(
      on_conflict:
        {:replace,
         [:provider_username, :access_token, :refresh_token, :token_expires_at, :updated_at]},
      conflict_target: [:provider, :user_id]
    )
  end

  def disconnect_account(user_id, provider) do
    case get_connected_account(user_id, provider) do
      nil -> {:error, :not_found}
      account -> Repo.delete(account)
    end
  end
end
