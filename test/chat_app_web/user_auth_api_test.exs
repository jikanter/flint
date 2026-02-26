defmodule ChatAppWeb.UserAuthApiTest do
  use ChatAppWeb.ConnCase, async: true

  import ChatApp.AccountsFixtures

  describe "require_authenticated_user_api/2" do
    test "allows authenticated user through and sets current_user", %{conn: conn} do
      user = user_fixture()
      conn = log_in_user(conn, user)

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/mobile/device_tokens", %{
          "token" => "test_token_#{System.unique_integer([:positive])}",
          "platform" => "apns"
        })

      assert json_response(conn, 200) == %{"status" => "ok"}
    end

    test "returns 401 JSON for unauthenticated request" do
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

    test "does not redirect unauthenticated API request" do
      conn = build_conn()

      conn =
        conn
        |> put_req_header("content-type", "application/json")
        |> post(~p"/api/mobile/device_tokens", %{
          "token" => "test",
          "platform" => "apns"
        })

      # Should return JSON 401, NOT a redirect to /users/log-in
      assert conn.status == 401
      refute conn.status == 302
    end
  end
end
