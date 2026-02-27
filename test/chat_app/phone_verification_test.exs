defmodule ChatApp.Accounts.PhoneVerificationTest do
  use ChatApp.DataCase

  alias ChatApp.Accounts.PhoneVerification

  import ChatApp.AccountsFixtures

  describe "hash_phone/1" do
    test "returns consistent hash for same number" do
      hash1 = PhoneVerification.hash_phone("+15551234567")
      hash2 = PhoneVerification.hash_phone("+15551234567")
      assert hash1 == hash2
    end

    test "returns different hashes for different numbers" do
      hash1 = PhoneVerification.hash_phone("+15551234567")
      hash2 = PhoneVerification.hash_phone("+15559876543")
      assert hash1 != hash2
    end

    test "returns hex-encoded string" do
      hash = PhoneVerification.hash_phone("+15551234567")
      assert is_binary(hash)
      assert String.match?(hash, ~r/^[0-9a-f]+$/)
    end
  end

  describe "StubAdapter" do
    test "send_code/1 returns success with code 000000" do
      assert {:ok, "000000"} = PhoneVerification.send_code("+15551234567")
    end

    test "verify_code/2 succeeds with correct code" do
      assert :ok = PhoneVerification.verify_code("+15551234567", "000000")
    end

    test "verify_code/2 fails with incorrect code" do
      assert {:error, :invalid_code} = PhoneVerification.verify_code("+15551234567", "123456")
    end
  end

  describe "complete_verification/2" do
    test "sets phone_hash and phone_verified on user" do
      user = user_fixture()
      {:ok, updated} = PhoneVerification.complete_verification(user, "+15551234567")
      assert updated.phone_verified == true
      assert updated.phone_hash == PhoneVerification.hash_phone("+15551234567")
    end
  end

  describe "phone_available?/1" do
    test "returns true for unused phone number" do
      assert PhoneVerification.phone_available?("+15559999999")
    end

    test "returns false after phone is verified" do
      user = user_fixture()
      PhoneVerification.complete_verification(user, "+15551111111")
      refute PhoneVerification.phone_available?("+15551111111")
    end
  end
end
