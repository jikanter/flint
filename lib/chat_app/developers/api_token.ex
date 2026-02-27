defmodule ChatApp.Developers.ApiToken do
  use Ecto.Schema
  import Ecto.Changeset
  import Ecto.Query

  @hash_algorithm :sha256
  @rand_size 32

  @valid_scopes ~w(read write admin)

  schema "api_tokens" do
    field :name, :string
    field :token_hash, :binary
    field :scopes, {:array, :string}
    field :last_used_at, :utc_datetime
    field :revoked_at, :utc_datetime

    belongs_to :user, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def valid_scopes, do: @valid_scopes

  @doc """
  Builds a new API token. Returns `{encoded_token, %ApiToken{}}`.
  The encoded token is what the user sees once; the hash is stored in DB.
  """
  def build_token(user, attrs) do
    token = :crypto.strong_rand_bytes(@rand_size)
    hashed_token = :crypto.hash(@hash_algorithm, token)

    {Base.url_encode64(token, padding: false),
     %__MODULE__{
       token_hash: hashed_token,
       name: attrs[:name] || attrs["name"],
       scopes: attrs[:scopes] || attrs["scopes"] || ["read"],
       user_id: user.id
     }}
  end

  def changeset(api_token, attrs) do
    api_token
    |> cast(attrs, [:name, :scopes])
    |> validate_required([:name, :scopes])
    |> validate_length(:name, min: 1, max: 100)
    |> validate_scopes()
  end

  defp validate_scopes(changeset) do
    validate_change(changeset, :scopes, fn :scopes, scopes ->
      invalid = Enum.reject(scopes, &(&1 in @valid_scopes))

      if invalid == [] do
        []
      else
        [scopes: "contains invalid scopes: #{Enum.join(invalid, ", ")}"]
      end
    end)
  end

  @doc """
  Returns a query that finds a non-revoked token by its hash, preloading the user.
  """
  def verify_token_query(encoded_token) do
    case Base.url_decode64(encoded_token, padding: false) do
      {:ok, decoded_token} ->
        hashed_token = :crypto.hash(@hash_algorithm, decoded_token)

        query =
          from t in __MODULE__,
            where: t.token_hash == ^hashed_token and is_nil(t.revoked_at),
            preload: [:user]

        {:ok, query}

      :error ->
        :error
    end
  end

  @doc """
  Returns a query to touch the last_used_at timestamp.
  """
  def touch_last_used_query(token_id) do
    from t in __MODULE__,
      where: t.id == ^token_id,
      update: [set: [last_used_at: ^DateTime.utc_now(:second)]]
  end
end
