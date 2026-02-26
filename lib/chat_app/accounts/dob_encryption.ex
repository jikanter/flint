defmodule ChatApp.Accounts.DobEncryption do
  @moduledoc """
  AES-256-GCM encryption for date of birth data.
  Uses Erlang :crypto directly without external dependencies.
  """

  @aad "flint-dob-v1"

  defp key do
    case Application.get_env(:chat_app, :dob_encryption_key) do
      nil ->
        # Generate a default key for dev/test (32 bytes)
        :crypto.strong_rand_bytes(32)

      key when is_binary(key) and byte_size(key) == 32 ->
        key

      key when is_binary(key) ->
        # Derive 32-byte key from shorter input
        :crypto.hash(:sha256, key)
    end
  end

  @doc "Encrypt a Date into a binary blob."
  def encrypt(%Date{} = date) do
    plaintext = Date.to_iso8601(date)
    iv = :crypto.strong_rand_bytes(12)

    {ciphertext, tag} =
      :crypto.crypto_one_time_aead(:aes_256_gcm, key(), iv, plaintext, @aad, true)

    # Pack as: iv <> tag <> ciphertext
    {:ok, iv <> tag <> ciphertext}
  end

  @doc "Decrypt an encrypted DOB binary back to a Date."
  def decrypt(<<iv::binary-12, tag::binary-16, ciphertext::binary>>) do
    case :crypto.crypto_one_time_aead(:aes_256_gcm, key(), iv, ciphertext, @aad, tag, false) do
      plaintext when is_binary(plaintext) ->
        {:ok, Date.from_iso8601!(plaintext)}

      :error ->
        {:error, :decryption_failed}
    end
  end

  def decrypt(_), do: {:error, :invalid_data}

  @doc "Calculate age from a date of birth."
  def age_from_dob(%Date{} = dob) do
    today = Date.utc_today()
    years = today.year - dob.year

    if Date.compare(Date.new!(today.year, dob.month, dob.day), today) == :gt do
      years - 1
    else
      years
    end
  end
end
