defmodule ChatApp.Developers.SlashCommand do
  use Ecto.Schema
  import Ecto.Changeset

  schema "slash_commands" do
    field :name, :string
    field :description, :string
    field :options, :map, default: %{}
    field :handler_url, :string

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :bot, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(command, attrs) do
    command
    |> cast(attrs, [:name, :description, :options, :handler_url])
    |> validate_required([:name, :description, :handler_url])
    |> validate_length(:name, min: 1, max: 32)
    |> validate_format(:name, ~r/^[a-z0-9_-]+$/,
      message: "only lowercase letters, numbers, hyphens, and underscores"
    )
    |> validate_length(:description, max: 100)
    |> validate_handler_url()
    |> unique_constraint([:server_id, :name])
  end

  defp validate_handler_url(changeset) do
    validate_change(changeset, :handler_url, fn :handler_url, url ->
      uri = URI.parse(url)

      if uri.scheme in ["https", "http"] and is_binary(uri.host) do
        []
      else
        [handler_url: "must be a valid URL"]
      end
    end)
  end
end
