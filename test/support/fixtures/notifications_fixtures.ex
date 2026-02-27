defmodule ChatApp.NotificationsFixtures do
  @moduledoc """
  Test helpers for creating entities via the `ChatApp.Notifications` context.
  """

  alias ChatApp.Notifications

  def unique_device_token,
    do:
      "token_#{System.unique_integer([:positive])}_#{:crypto.strong_rand_bytes(16) |> Base.encode16()}"

  def unique_device_id, do: "device_#{System.unique_integer([:positive])}"

  def valid_device_token_attributes(attrs \\ %{}) do
    Enum.into(attrs, %{
      token: unique_device_token(),
      platform: "apns",
      device_id: unique_device_id()
    })
  end

  def device_token_fixture(user, attrs \\ %{}) do
    attrs = valid_device_token_attributes(attrs)

    {:ok, device_token} =
      Notifications.register_device(
        user.id,
        attrs.token,
        attrs.platform,
        attrs[:device_id]
      )

    device_token
  end
end
