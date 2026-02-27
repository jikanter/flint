defmodule ChatApp.Chat.SoundboardSound do
  use Ecto.Schema
  import Ecto.Changeset

  schema "soundboard_sounds" do
    field :name, :string
    field :audio_url, :string
    field :emoji, :string
    field :volume, :float, default: 1.0

    belongs_to :server, ChatApp.Chat.Server
    belongs_to :uploaded_by, ChatApp.Accounts.User

    timestamps(type: :utc_datetime)
  end

  def changeset(sound, attrs) do
    sound
    |> cast(attrs, [:name, :audio_url, :emoji, :volume])
    |> validate_required([:name, :audio_url])
    |> validate_length(:name, max: 50)
    |> validate_length(:emoji, max: 32)
    |> validate_number(:volume, greater_than_or_equal_to: 0.0, less_than_or_equal_to: 2.0)
  end
end
