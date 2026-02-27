defmodule ChatApp.Accounts.PhoneVerification do
  @moduledoc """
  Phone verification with adapter pattern.
  Uses StubAdapter by default (always succeeds with code "000000").
  Configure :phone_verification_adapter in config for production (e.g., TwilioAdapter).
  """

  import Ecto.Query
  alias ChatApp.Repo
  alias ChatApp.Accounts.User

  @adapter Application.compile_env(
             :chat_app,
             :phone_verification_adapter,
             ChatApp.Accounts.PhoneVerification.StubAdapter
           )

  @doc "Sends a verification code to the given phone number."
  def send_code(phone_number) do
    @adapter.send_code(phone_number)
  end

  @doc "Verifies the code entered by the user."
  def verify_code(phone_number, code) do
    @adapter.verify_code(phone_number, code)
  end

  @doc "Hashes a phone number for storage (never store plaintext)."
  def hash_phone(phone_number) when is_binary(phone_number) do
    :crypto.hash(:sha256, phone_number) |> Base.encode16(case: :lower)
  end

  @doc "Checks if a phone number is already verified by another account."
  def phone_available?(phone_number) do
    hash = hash_phone(phone_number)
    not Repo.exists?(from(u in User, where: u.phone_hash == ^hash))
  end

  @doc "Completes phone verification for a user."
  def complete_verification(%User{} = user, phone_number) do
    hash = hash_phone(phone_number)

    user
    |> Ecto.Changeset.change(%{phone_hash: hash, phone_verified: true})
    |> Repo.update()
  end

  # --- Adapters ---

  defmodule StubAdapter do
    @moduledoc "Stub adapter for development. Always succeeds with code '000000'."

    def send_code(_phone_number), do: {:ok, "000000"}

    def verify_code(_phone_number, "000000"), do: :ok
    def verify_code(_phone_number, _code), do: {:error, :invalid_code}
  end

  defmodule TwilioAdapter do
    @moduledoc "Placeholder for Twilio Verify API integration."

    def send_code(_phone_number) do
      # TODO: Integrate with Twilio Verify API
      {:error, :not_configured}
    end

    def verify_code(_phone_number, _code) do
      {:error, :not_configured}
    end
  end
end
