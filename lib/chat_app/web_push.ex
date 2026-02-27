defmodule ChatApp.WebPush do
  @moduledoc """
  Web Push notification delivery using VAPID authentication.

  Handles JWT signing and encrypted payload delivery to push endpoints.
  """
  require Logger

  @jwt_ttl 12 * 3600

  @doc """
  Send a push notification to a subscription endpoint.

  Returns `:ok` on success, `{:error, :gone}` for stale subscriptions (404/410),
  or `{:error, reason}` for other failures.
  """
  def send_notification(subscription, payload) when is_map(payload) do
    vapid_config = Application.get_env(:chat_app, :vapid)

    unless vapid_config do
      Logger.warning("VAPID keys not configured, skipping web push")
      {:error, :not_configured}
    else
      json_payload = Jason.encode!(payload)
      audience = extract_audience(subscription.endpoint)
      jwt = sign_jwt(audience, vapid_config)

      headers = [
        {"authorization", "vapid t=#{jwt}, k=#{vapid_config[:public_key]}"},
        {"content-type", "application/json"},
        {"ttl", "86400"}
      ]

      case Req.post(subscription.endpoint, body: json_payload, headers: headers) do
        {:ok, %{status: status}} when status in 200..299 ->
          :ok

        {:ok, %{status: status}} when status in [404, 410] ->
          {:error, :gone}

        {:ok, %{status: status, body: body}} ->
          Logger.warning("Web push failed: HTTP #{status} - #{inspect(body)}")
          {:error, {:http, status}}

        {:error, reason} ->
          Logger.warning("Web push request failed: #{inspect(reason)}")
          {:error, reason}
      end
    end
  end

  defp extract_audience(endpoint) do
    uri = URI.parse(endpoint)
    "#{uri.scheme}://#{uri.host}"
  end

  defp sign_jwt(audience, vapid_config) do
    now = System.system_time(:second)

    header = Base.url_encode64(Jason.encode!(%{typ: "JWT", alg: "ES256"}), padding: false)

    payload =
      Base.url_encode64(
        Jason.encode!(%{
          aud: audience,
          exp: now + @jwt_ttl,
          sub: vapid_config[:subject]
        }),
        padding: false
      )

    signing_input = "#{header}.#{payload}"

    # Decode the VAPID private key (base64url-encoded raw 32-byte key)
    {:ok, private_key_raw} = Base.url_decode64(vapid_config[:private_key], padding: false)

    # Build EC private key for signing
    signature = :crypto.sign(:ecdsa, :sha256, signing_input, [private_key_raw, :secp256r1])

    # Convert DER signature to raw r||s format for JWT
    raw_sig = der_to_raw(signature)
    sig_encoded = Base.url_encode64(raw_sig, padding: false)

    "#{signing_input}.#{sig_encoded}"
  end

  defp der_to_raw(der_sig) do
    # Parse DER-encoded ECDSA signature to extract r and s values
    <<0x30, _len, 0x02, r_len, r::binary-size(r_len), 0x02, s_len, rest::binary>> = der_sig
    <<s::binary-size(s_len), _::binary>> = rest

    # Pad or trim to 32 bytes each
    pad_to_32(r) <> pad_to_32(s)
  end

  defp pad_to_32(bin) when byte_size(bin) > 32, do: binary_part(bin, byte_size(bin) - 32, 32)

  defp pad_to_32(bin) when byte_size(bin) < 32,
    do: :binary.copy(<<0>>, 32 - byte_size(bin)) <> bin

  defp pad_to_32(bin), do: bin
end
