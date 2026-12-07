defmodule StudioWeb.Auth do
  import Plug.Conn
  import Phoenix.Controller

  alias Studio.User

  def fetch_user(conn, _opts) do
    assign(conn, :current_user, User.get(get_session(conn, :uid)))
  end

  def need_user(conn, _opts) do
    if conn.assigns[:current_user] do
      conn
    else
      conn |> redirect(to: "/login") |> halt()
    end
  end

  def need_owner(conn, _opts) do
    if User.owner?(conn.assigns[:current_user]) do
      conn
    else
      conn |> redirect(to: "/") |> halt()
    end
  end

  def on_mount(:user, _params, session, socket) do
    socket =
      Phoenix.Component.assign_new(socket, :current_user, fn -> User.get(session["uid"]) end)

    if socket.assigns.current_user do
      {:cont, socket}
    else
      {:halt, Phoenix.LiveView.redirect(socket, to: "/login")}
    end
  end

  def on_mount(:owner, _params, session, socket) do
    socket =
      Phoenix.Component.assign_new(socket, :current_user, fn -> User.get(session["uid"]) end)

    if User.owner?(socket.assigns.current_user) do
      {:cont, socket}
    else
      {:halt, Phoenix.LiveView.redirect(socket, to: "/")}
    end
  end
end
