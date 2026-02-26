defmodule ChatApp.Notifications.DeviceTokenTest do
  use ChatApp.DataCase, async: true

  alias ChatApp.Notifications.DeviceToken
  import ChatApp.AccountsFixtures

  describe "changeset/2" do
    test "valid with required attributes" do
      user = user_fixture()

      changeset =
        DeviceToken.changeset(%DeviceToken{}, %{
          token: "test_token_123",
          platform: "apns",
          user_id: user.id
        })

      assert changeset.valid?
    end

    test "valid with all attributes" do
      user = user_fixture()

      changeset =
        DeviceToken.changeset(%DeviceToken{}, %{
          token: "test_token_456",
          platform: "fcm",
          device_id: "device_abc",
          user_id: user.id,
          last_seen_at: DateTime.utc_now()
        })

      assert changeset.valid?
    end

    test "requires token" do
      user = user_fixture()

      changeset =
        DeviceToken.changeset(%DeviceToken{}, %{
          platform: "apns",
          user_id: user.id
        })

      assert %{token: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires platform" do
      user = user_fixture()

      changeset =
        DeviceToken.changeset(%DeviceToken{}, %{
          token: "test_token",
          user_id: user.id
        })

      assert %{platform: ["can't be blank"]} = errors_on(changeset)
    end

    test "requires user_id" do
      changeset =
        DeviceToken.changeset(%DeviceToken{}, %{
          token: "test_token",
          platform: "apns"
        })

      assert %{user_id: ["can't be blank"]} = errors_on(changeset)
    end

    test "validates platform is apns or fcm" do
      user = user_fixture()

      changeset =
        DeviceToken.changeset(%DeviceToken{}, %{
          token: "test_token",
          platform: "web_push",
          user_id: user.id
        })

      assert %{platform: ["is invalid"]} = errors_on(changeset)
    end

    test "accepts apns platform" do
      user = user_fixture()

      changeset =
        DeviceToken.changeset(%DeviceToken{}, %{
          token: "apns_token",
          platform: "apns",
          user_id: user.id
        })

      assert changeset.valid?
    end

    test "accepts fcm platform" do
      user = user_fixture()

      changeset =
        DeviceToken.changeset(%DeviceToken{}, %{
          token: "fcm_token",
          platform: "fcm",
          user_id: user.id
        })

      assert changeset.valid?
    end

    test "enforces unique token constraint" do
      user = user_fixture()
      token = "duplicate_token_#{System.unique_integer([:positive])}"

      {:ok, _} =
        %DeviceToken{}
        |> DeviceToken.changeset(%{token: token, platform: "apns", user_id: user.id})
        |> Repo.insert()

      {:error, changeset} =
        %DeviceToken{}
        |> DeviceToken.changeset(%{token: token, platform: "fcm", user_id: user.id})
        |> Repo.insert()

      assert %{token: ["has already been taken"]} = errors_on(changeset)
    end
  end
end
