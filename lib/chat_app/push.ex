defmodule ChatApp.Push do
  @moduledoc """
  Push notification dispatcher supervisor.
  Conditionally starts APNs and FCM workers based on config.
  """

  use Supervisor

  def start_link(init_arg) do
    Supervisor.start_link(__MODULE__, init_arg, name: __MODULE__)
  end

  @impl true
  def init(_init_arg) do
    children =
      []
      |> maybe_add_apns()
      |> maybe_add_goth()
      |> maybe_add_fcm()

    Supervisor.init(children, strategy: :one_for_one)
  end

  defp maybe_add_apns(children) do
    case Application.get_env(:chat_app, ChatApp.Push.APNS) do
      nil -> children
      _config -> children ++ [ChatApp.Push.APNS]
    end
  end

  defp maybe_add_goth(children) do
    case Application.get_env(:chat_app, ChatApp.Push.Goth) do
      nil -> children
      config -> children ++ [{Goth, Keyword.put(config, :name, ChatApp.Push.Goth)}]
    end
  end

  defp maybe_add_fcm(children) do
    case Application.get_env(:chat_app, ChatApp.Push.FCM) do
      nil -> children
      _config -> children ++ [ChatApp.Push.FCM]
    end
  end

  @doc """
  Returns true if push notifications are configured and enabled.
  """
  def enabled? do
    Application.get_env(:chat_app, :push_enabled, false)
  end
end
