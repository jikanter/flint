defmodule ChatApp.Accounts.TotpTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Accounts

  setup do
    {:ok, user} = Accounts.register_user(%{email: "totp@test.com", username: "totp_user"})
    %{user: user}
  end

  describe "generate_totp_secret/1" do
    test "generates and saves a TOTP secret", %{user: user} do
      assert {:ok, updated_user, secret} = Accounts.generate_totp_secret(user)
      assert is_binary(secret)
      assert byte_size(secret) > 0
      assert updated_user.totp_secret == secret
    end
  end

  describe "totp_uri/2" do
    test "generates otpauth URI", %{user: user} do
      {:ok, _user, secret} = Accounts.generate_totp_secret(user)
      uri = Accounts.totp_uri(user, secret)
      assert String.starts_with?(uri, "otpauth://totp/")
      assert uri =~ "Flint"
    end
  end

  describe "enable_totp/3" do
    test "enables TOTP with valid code", %{user: user} do
      {:ok, _user, secret} = Accounts.generate_totp_secret(user)
      code = NimbleTOTP.verification_code(secret)

      assert {:ok, enabled_user, backup_codes} = Accounts.enable_totp(user, code, secret)
      assert enabled_user.totp_enabled
      assert length(backup_codes) == 10
    end

    test "rejects invalid code", %{user: user} do
      {:ok, _user, secret} = Accounts.generate_totp_secret(user)
      assert {:error, :invalid_code} = Accounts.enable_totp(user, "000000", secret)
    end
  end

  describe "verify_totp/2" do
    test "verifies valid TOTP code", %{user: user} do
      {:ok, _user, secret} = Accounts.generate_totp_secret(user)
      code = NimbleTOTP.verification_code(secret)
      {:ok, enabled_user, _} = Accounts.enable_totp(user, code, secret)

      new_code = NimbleTOTP.verification_code(secret)
      assert Accounts.verify_totp(enabled_user, new_code)
    end

    test "rejects invalid code", %{user: user} do
      {:ok, _user, secret} = Accounts.generate_totp_secret(user)
      code = NimbleTOTP.verification_code(secret)
      {:ok, enabled_user, _} = Accounts.enable_totp(user, code, secret)

      refute Accounts.verify_totp(enabled_user, "000000")
    end
  end

  describe "disable_totp/1" do
    test "disables TOTP", %{user: user} do
      {:ok, _user, secret} = Accounts.generate_totp_secret(user)
      code = NimbleTOTP.verification_code(secret)
      {:ok, enabled_user, _} = Accounts.enable_totp(user, code, secret)

      assert {:ok, disabled_user} = Accounts.disable_totp(enabled_user)
      refute disabled_user.totp_enabled
      assert is_nil(disabled_user.totp_secret)
    end
  end
end
