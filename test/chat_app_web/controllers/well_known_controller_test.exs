defmodule ChatAppWeb.WellKnownControllerTest do
  use ChatAppWeb.ConnCase, async: true

  describe "GET /.well-known/apple-app-site-association" do
    test "returns valid AASA JSON", %{conn: conn} do
      conn = get(conn, ~p"/.well-known/apple-app-site-association")
      response = json_response(conn, 200)

      assert %{"applinks" => applinks} = response
      assert %{"details" => [detail | _]} = applinks

      assert detail["paths"]
      assert is_list(detail["paths"])
      assert "/users/log-in/*" in detail["paths"]
      assert "/invite/*" in detail["paths"]
      assert "/chat/*" in detail["paths"]
      assert "/dm/*" in detail["paths"]
    end

    test "includes the bundle ID in appID", %{conn: conn} do
      conn = get(conn, ~p"/.well-known/apple-app-site-association")
      response = json_response(conn, 200)

      [detail | _] = response["applinks"]["details"]
      assert detail["appID"] =~ "chat.getflint.mobile"
    end

    test "includes webcredentials section", %{conn: conn} do
      conn = get(conn, ~p"/.well-known/apple-app-site-association")
      response = json_response(conn, 200)

      assert %{"webcredentials" => %{"apps" => apps}} = response
      assert is_list(apps)
      assert length(apps) > 0
    end

    test "returns application/json content type", %{conn: conn} do
      conn = get(conn, ~p"/.well-known/apple-app-site-association")
      assert {"content-type", content_type} = List.keyfind(conn.resp_headers, "content-type", 0)
      assert content_type =~ "application/json"
    end
  end

  describe "GET /.well-known/assetlinks.json" do
    test "returns valid Digital Asset Links JSON", %{conn: conn} do
      conn = get(conn, ~p"/.well-known/assetlinks.json")
      response = json_response(conn, 200)

      assert is_list(response)
      assert [link | _] = response
      assert link["relation"] == ["delegate_permission/common.handle_all_urls"]
    end

    test "includes Android package name", %{conn: conn} do
      conn = get(conn, ~p"/.well-known/assetlinks.json")
      [link | _] = json_response(conn, 200)

      assert link["target"]["namespace"] == "android_app"
      assert link["target"]["package_name"] == "chat.getflint.mobile"
    end

    test "includes sha256_cert_fingerprints array", %{conn: conn} do
      conn = get(conn, ~p"/.well-known/assetlinks.json")
      [link | _] = json_response(conn, 200)

      assert is_list(link["target"]["sha256_cert_fingerprints"])
    end

    test "returns application/json content type", %{conn: conn} do
      conn = get(conn, ~p"/.well-known/assetlinks.json")
      assert {"content-type", content_type} = List.keyfind(conn.resp_headers, "content-type", 0)
      assert content_type =~ "application/json"
    end
  end
end
