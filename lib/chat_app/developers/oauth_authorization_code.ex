defmodule ChatApp.Developers.OauthAuthorizationCode do
  use Ecto.Schema
  import Ecto.Query

  @hash_algorithm :sha256
  @code_validity_minutes 10

  schema "oauth_authorization_codes" do
    field :code_hash, :binary
    field :scopes, {:array, :string}
    field :redirect_uri, :string
    field :expires_at, :utc_datetime
    field :used_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User
    belongs_to :application, ChatApp.Developers.OauthApplication

    timestamps(type: :utc_datetime)
  end

  @doc """
  Builds an authorization code. Returns `{encoded_code, %OauthAuthorizationCode{}}`.
  """
  def build_code(user, application, scopes, redirect_uri) do
    code = :crypto.strong_rand_bytes(32)
    hashed_code = :crypto.hash(@hash_algorithm, code)
    expires_at = DateTime.add(DateTime.utc_now(:second), @code_validity_minutes * 60, :second)

    {Base.url_encode64(code, padding: false),
     %__MODULE__{
       code_hash: hashed_code,
       scopes: scopes,
       redirect_uri: redirect_uri,
       expires_at: expires_at,
       user_id: user.id,
       application_id: application.id
     }}
  end

  def verify_code_query(encoded_code) do
    case Base.url_decode64(encoded_code, padding: false) do
      {:ok, decoded_code} ->
        hashed_code = :crypto.hash(@hash_algorithm, decoded_code)
        now = DateTime.utc_now(:second)

        query =
          from(c in __MODULE__,
            where:
              c.code_hash == ^hashed_code and
                is_nil(c.used_at) and
                c.expires_at > ^now,
            preload: [:application, :user]
          )

        {:ok, query}

      :error ->
        :error
    end
  end
end
