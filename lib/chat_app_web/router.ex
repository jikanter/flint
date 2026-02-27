defmodule ChatAppWeb.Router do
  use ChatAppWeb, :router

  import ChatAppWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {ChatAppWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_scope_for_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :stripe_webhook do
    plug :accepts, ["json"]
    plug ChatAppWeb.Plugs.RawBodyReader
  end

  scope "/", ChatAppWeb do
    pipe_through :browser

    get "/", PageController, :home
  end

  # Well-known files for Universal Links (iOS) and App Links (Android)
  scope "/.well-known", ChatAppWeb do
    pipe_through :api

    get "/apple-app-site-association", WellKnownController, :apple_app_site_association
    get "/assetlinks.json", WellKnownController, :assetlinks
  end

  # Mobile API endpoints (device token registration)
  scope "/api/mobile", ChatAppWeb do
    pipe_through [:api, :fetch_session, :fetch_current_scope_for_user, :require_authenticated_user_api]

    post "/device_tokens", MobileController, :register_device
    delete "/device_tokens", MobileController, :unregister_device
  end

  # Web push subscription API
  scope "/api/push", ChatAppWeb do
    pipe_through [:api, :fetch_session, :fetch_current_scope_for_user, :require_authenticated_user_api]

    post "/subscribe", WebPushController, :subscribe
    delete "/subscribe", WebPushController, :unsubscribe
  end

  # Stripe webhooks - must be outside browser pipeline (no CSRF)
  scope "/webhooks", ChatAppWeb do
    pipe_through :stripe_webhook

    post "/stripe", StripeWebhookController, :handle
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:chat_app, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: ChatAppWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", ChatAppWeb do
    pipe_through [:browser, :redirect_if_user_is_authenticated]

    get "/users/register", UserRegistrationController, :new
    post "/users/register", UserRegistrationController, :create
  end

  scope "/", ChatAppWeb do
    pipe_through [:browser, :require_authenticated_user]

    get "/users/settings", UserSettingsController, :edit
    put "/users/settings", UserSettingsController, :update
    get "/users/settings/confirm-email/:token", UserSettingsController, :confirm_email

    live_session :chat, on_mount: [{ChatAppWeb.UserAuth, :ensure_authenticated}] do
      live "/chat", ChatLive
      live "/chat/servers/:server_id", ChatLive
      live "/chat/servers/:server_id/channels/:channel_id", ChatLive
      live "/invite/:code", InviteLive
      live "/profile", UserProfileLive
      live "/profile/:user_id", UserProfileLive
      live "/dm", DmLive
      live "/dm/:conversation_id", DmLive
      live "/pricing", PricingLive
      live "/onboarding", OnboardingLive
      live "/discover", DiscoverLive
      live "/shop", ShopLive
    end

    # OAuth callbacks (requires authentication)
    get "/oauth/:provider/callback", OAuthController, :callback
  end

  scope "/", ChatAppWeb do
    pipe_through [:browser]

    get "/users/log-in", UserSessionController, :new
    get "/users/log-in/:token", UserSessionController, :confirm
    post "/users/log-in", UserSessionController, :create
    delete "/users/log-out", UserSessionController, :delete
    get "/users/two-factor", TotpController, :challenge
    post "/users/two-factor", TotpController, :verify
  end
end
