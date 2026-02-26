defmodule ChatApp.Accounts.DobEncryptionTest do
  use ExUnit.Case, async: true

  alias ChatApp.Accounts.DobEncryption

  describe "encrypt/1 and decrypt/1" do
    test "round-trips a date" do
      date = ~D[2000-06-15]
      {:ok, encrypted} = DobEncryption.encrypt(date)
      assert is_binary(encrypted)
      assert {:ok, ^date} = DobEncryption.decrypt(encrypted)
    end

    test "encrypted data is not the plaintext" do
      date = ~D[1990-01-01]
      {:ok, encrypted} = DobEncryption.encrypt(date)
      refute encrypted =~ "1990"
    end
  end

  describe "age_from_dob/1" do
    test "calculates age correctly" do
      today = Date.utc_today()
      dob = Date.new!(today.year - 25, today.month, today.day)
      assert DobEncryption.age_from_dob(dob) == 25
    end

    test "handles birthday not yet passed this year" do
      today = Date.utc_today()
      # Set DOB to tomorrow's month/day, age - 1 year
      future_dob =
        case Date.new(today.year - 20, today.month, min(today.day + 1, 28)) do
          {:ok, date} -> date
          {:error, _} -> Date.new!(today.year - 20, today.month + 1, 1)
        end

      assert DobEncryption.age_from_dob(future_dob) == 19
    end
  end
end
