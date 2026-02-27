defmodule ChatApp.Developers.OauthApplication do
  use Ecto.Schema
  import Ecto.Changeset

  @hash_algorithm :sha256

  schema "oauth_applications" do
    field :name, :string
    field :client_id, :string
    field :client_secret_hash, :binary
    field :redirect_uris, {:array, :string}
    field :scopes, {:array, :string}

    belongs_to :owner, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(app, attrs) do
    app
    |> cast(attrs, [:name, :redirect_uris, :scopes])
    |> validate_required([:name, :redirect_uris])
    |> validate_length(:name, min: 1, max: 100)
    |> validate_redirect_uris()
  end

  @doc """
  Generates client_id and client_secret for a new OAuth application.
  Returns `{client_secret, changeset}` where client_secret is shown once.
  """
  def build_credentials(app) do
    client_id = Base.url_encode64(:crypto.strong_rand_bytes(16), padding: false)
    client_secret = Base.url_encode64(:crypto.strong_rand_bytes(32), padding: false)
    secret_hash = :crypto.hash(@hash_algorithm, client_secret)

    changeset =
      app
      |> Ecto.Changeset.change(%{
        client_id: client_id,
        client_secret_hash: secret_hash
      })

    {client_secret, changeset}
  end

  def verify_secret(app, client_secret) do
    hash = :crypto.hash(@hash_algorithm, client_secret)
    :crypto.hash_equals(app.client_secret_hash, hash)
  end

  defp validate_redirect_uris(changeset) do
    validate_change(changeset, :redirect_uris, fn :redirect_uris, uris ->
      invalid =
        Enum.reject(uris, fn uri ->
          parsed = URI.parse(uri)
          parsed.scheme in ["https", "http"] and is_binary(parsed.host)
        end)

      if invalid == [], do: [], else: [redirect_uris: "contains invalid URIs"]
    end)
  end
end
