defmodule ChatAppWeb.MobileControllerTest do
  use ChatAppWeb.ConnCase, async: true

  import ChatApp.NotificationsFixtures

  alias ChatApp.Notifications

  setup :register_and_log_in_user

  describe "POST /api/mobile/device_tokens" do
    test "registers a new device token", %{conn: conn} do
      token = unique_device_token()

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/mobile/device_tokens", %{
          "token" => token,
          "platform" => "apns"
        })

      assert json_response(conn, 200) == %{"status" => "ok"}
    end

    test "registers a token with device_id", %{conn: conn} do
      token = unique_device_token()
      device_id = unique_device_id()

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/mobile/device_tokens", %{
          "token" => token,
          "platform" => "fcm",
          "device_id" => device_id
        })

      assert json_response(conn, 200) == %{"status" => "ok"}
    end

    test "returns 422 for invalid platform", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/mobile/device_tokens", %{
          "token" => unique_device_token(),
          "platform" => "invalid"
        })

      assert json_response(conn, 422)
    end

    test "associates token with the authenticated user", %{conn: conn, user: user} do
      token = unique_device_token()

      conn
      |> put_req_header("content-type", "application/json")
      |> post(~p"/api/mobile/device_tokens", %{
        "token" => token,
        "platform" => "apns"
      })

      [device_token] = Notifications.list_device_tokens(user.id)
      assert device_token.token == token
      assert device_token.platform == "apns"
    end

    test "returns 401 when not authenticated" do
      conn = build_conn()

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/mobile/device_tokens", %{
          "token" => "test",
          "platform" => "apns"
        })

      assert json_response(conn, 401) == %{"error" => "authentication_required"}
    end
  end

  describe "DELETE /api/mobile/device_tokens" do
    test "removes a device token", %{conn: conn, user: user} do
      dt = device_token_fixture(user)

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> delete(~p"/api/mobile/device_tokens", %{"token" => dt.token})

      assert json_response(conn, 200) == %{"status" => "ok"}
      assert [] = Notifications.list_device_tokens(user.id)
    end

    test "returns ok even when token does not exist", %{conn: conn} do
      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> delete(~p"/api/mobile/device_tokens", %{"token" => "nonexistent"})

      assert json_response(conn, 200) == %{"status" => "ok"}
    end

    test "returns 401 when not authenticated" do
      conn = build_conn()

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> delete(~p"/api/mobile/device_tokens", %{"token" => "test"})

      assert json_response(conn, 401) == %{"error" => "authentication_required"}
    end
  end
end
