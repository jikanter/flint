defmodule ChatApp.Voice.IceConfig do
  @moduledoc """
  ICE server configuration for WebRTC connections.

  Reads TURN configuration from environment variables (TURN_HOST, TURN_PORT, TURN_SECRET).
  Falls back to STUN-only when TURN is not configured.
  """

  @default_stun_url "stun:stun.l.google.com:19302"
  @credential_ttl_seconds 86_400

  @doc """
  Returns ICE servers for ExWebRTC.PeerConnection (server-side).
  Accepts optional keyword overrides for testing.
  """
  def ice_servers(opts \\ []) do
    turn_host = Keyword.get(opts, :turn_host, turn_host())
    turn_port = Keyword.get(opts, :turn_port, turn_port())
    turn_secret = Keyword.get(opts, :turn_secret, turn_secret())

    stun = [%{urls: @default_stun_url}]

    if turn_host && turn_secret do
      {username, credential} = generate_turn_credentials(turn_secret)

      turn = %{
        urls: [
          "turn:#{turn_host}:#{turn_port}?transport=udp",
          "turn:#{turn_host}:#{turn_port}?transport=tcp"
        ],
        username: username,
        credential: credential
      }

      stun ++ [turn]
    else
      stun
    end
  end

  @doc """
  Returns ICE servers in a format suitable for the browser's RTCPeerConnection.
  """
  def client_ice_servers(opts \\ []) do
    ice_servers(opts)
  end

  @doc """
  Generates time-limited TURN credentials using the shared secret.
  Uses the TURN REST API convention (RFC 5389 long-term credentials).
  """
  def generate_turn_credentials(secret) do
    timestamp = System.system_time(:second) + @credential_ttl_seconds
    username = "#{timestamp}:#{:crypto.strong_rand_bytes(4) |> Base.encode16(case: :lower)}"
    credential = :crypto.mac(:hmac, :sha, secret, username) |> Base.encode64()
    {username, credential}
  end

  defp turn_host, do: System.get_env("TURN_HOST")
  defp turn_port, do: System.get_env("TURN_PORT", "3478") |> String.to_integer()
  defp turn_secret, do: System.get_env("TURN_SECRET")
end
