defmodule StudioWeb.Router do
  use StudioWeb, :router

  import StudioWeb.Auth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {StudioWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_user
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", StudioWeb do
    pipe_through :browser

    get "/login", SessionController, :new
    post "/login", SessionController, :create
    delete "/logout", SessionController, :delete
  end

  scope "/", StudioWeb do
    pipe_through [:browser, :need_user]

    live_session :user, on_mount: [{StudioWeb.Auth, :user}] do
      live "/", ScheduleLive, :index
      live "/classes/:id", BookingLive, :show
      live "/bookings", MyBookingsLive, :index
    end
  end

  scope "/admin", StudioWeb.Admin do
    pipe_through [:browser, :need_user, :need_owner]

    live_session :owner, on_mount: [{StudioWeb.Auth, :owner}] do
      live "/classes", ClassEditorLive, :index
      live "/classes/:id", AttendeesLive, :show
    end
  end

  if Application.compile_env(:studio, :dev_routes) do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: StudioWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end
end
