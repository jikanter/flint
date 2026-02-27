defmodule ChatApp.Developers.OauthAccessToken do
  use Ecto.Schema
  import Ecto.Query

  @hash_algorithm :sha256
  @token_validity_hours 1

  schema "oauth_access_tokens" do
    field :token_hash, :binary
    field :scopes, {:array, :string}
    field :expires_at, :utc_datetime
    field :revoked_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :application, ChatApp.Developers.OauthApplication

    timestamps(type: :utc_datetime)
  end

  @doc """
  Builds an access token. Returns `{encoded_token, %OauthAccessToken{}}`.
  """
  def build_token(user, application, scopes) do
    token = :crypto.strong_rand_bytes(32)
    hashed_token = :crypto.hash(@hash_algorithm, token)
    expires_at = DateTime.add(DateTime.utc_now(:second), @token_validity_hours * 3600, :second)

    {Base.url_encode64(token, padding: false),
     %__MODULE__{
       token_hash: hashed_token,
       scopes: scopes,
       expires_at: expires_at,
       user_id: user.id,
       application_id: application.id
     }}
  end

  def verify_token_query(encoded_token) do
    case Base.url_decode64(encoded_token, padding: false) do
      {:ok, decoded_token} ->
        hashed_token = :crypto.hash(@hash_algorithm, decoded_token)
        now = DateTime.utc_now(:second)

        query =
          from(t in __MODULE__,
            where:
              t.token_hash == ^hashed_token and
                is_nil(t.revoked_at) and
                t.expires_at > ^now,
            preload: [:user]
          )

        {:ok, query}

      :error ->
        :error
    end
  end
end
