defmodule ChatApp.Push.FCM do
  @moduledoc """
  FCM push notification worker using Pigeon.
  """

  use Pigeon.Dispatcher, otp_app: :chat_app
end
