defmodule ChatAppWeb.GatewaySocket do
  use Phoenix.Socket

  alias ChatApp.Developers

  channel "gateway:events", ChatAppWeb.GatewayChannel

  @impl true
  def connect(%{"token" => token}, socket, _connect_info) do
    case Developers.get_token_and_user(token) do
      {api_token, user} when not is_nil(user) ->
        {:ok,
         socket
         |> assign(:current_user, user)
         |> assign(:api_token, api_token)}

      _ ->
        :error
    end
  end

  def connect(_params, _socket, _connect_info), do: :error

  @impl true
  def id(socket), do: "gateway:#{socket.assigns.current_user.id}"
end
