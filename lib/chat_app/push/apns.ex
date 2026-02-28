defmodule ChatApp.Push.APNS do
  @moduledoc """
  APNs push notification worker using Pigeon.
  """

  use Pigeon.Dispatcher, otp_app: :chat_app
end
