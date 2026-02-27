defmodule ChatApp.Developers.Webhook do
  use Ecto.Schema
  import Ecto.Changeset

  @valid_events ~w(
    message.create message.update message.delete
    member.join member.leave
    channel.create channel.update channel.delete
  )

  schema "webhooks" do
    field :url, :string
    field :secret, :binary
    field :events, {:array, :string}
    field :active, :boolean, default: true

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :creator, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def valid_events, do: @valid_events

  def changeset(webhook, attrs) do
    webhook
    |> cast(attrs, [:url, :events, :active])
    |> validate_required([:url, :events])
    |> validate_url()
    |> validate_events()
  end

  defp validate_url(changeset) do
    validate_change(changeset, :url, fn :url, url ->
      uri = URI.parse(url)

      if uri.scheme == "https" and is_binary(uri.host) and uri.host != "" do
        []
      else
        [url: "must be a valid HTTPS URL"]
      end
    end)
  end

  defp validate_events(changeset) do
    validate_change(changeset, :events, fn :events, events ->
      invalid = Enum.reject(events, &(&1 in @valid_events))

      if invalid == [] do
        []
      else
        [events: "contains invalid events: #{Enum.join(invalid, ", ")}"]
      end
    end)
  end
end
