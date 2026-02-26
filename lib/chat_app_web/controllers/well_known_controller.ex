defmodule ChatAppWeb.WellKnownController do
  use ChatAppWeb, :controller

  @doc """
  Serves the Apple App Site Association file for Universal Links.
  This allows iOS to intercept matching URLs and open them in the Flint app.
  """
  def apple_app_site_association(conn, _params) do
    # Team ID and bundle ID should be configured per environment
    team_id = System.get_env("APPLE_TEAM_ID", "TEAMID")
    bundle_id = "chat.getflint.mobile"

    aasa = %{
      applinks: %{
        apps: [],
        details: [
          %{
            appID: "#{team_id}.#{bundle_id}",
            paths: [
              "/users/log-in/*",
              "/invite/*",
              "/chat/*",
              "/dm/*"
            ]
          }
        ]
      },
      webcredentials: %{
        apps: ["#{team_id}.#{bundle_id}"]
      }
    }

    conn
    |> put_resp_content_type("application/json")
    |> json(aasa)
  end

  @doc """
  Serves the Android Digital Asset Links file for App Links.
  This allows Android to intercept matching URLs and open them in the Flint app.
  """
  def assetlinks(conn, _params) do
    # SHA-256 fingerprint of the Android signing certificate
    fingerprint = System.get_env("ANDROID_CERT_SHA256", "")

    links = [
      %{
        relation: ["delegate_permission/common.handle_all_urls"],
        target: %{
          namespace: "android_app",
          package_name: "chat.getflint.mobile",
          sha256_cert_fingerprints: [fingerprint]
        }
      }
    ]

    conn
    |> put_resp_content_type("application/json")
    |> json(links)
  end
end
