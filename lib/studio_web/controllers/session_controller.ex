defmodule StudioWeb.SessionController do
  use StudioWeb, :controller

  def new(conn, _params) do
    if conn.assigns[:current_user] do
      redirect(conn, to: ~p"/")
    else
      render(conn, :new,
        form: Phoenix.Component.to_form(%{"email" => "", "password" => ""}, as: "u"),
        page_title: "Log in"
      )
    end
  end

  def create(conn, %{"u" => %{"email" => email, "password" => pw}}) do
    case Studio.User.auth(email, pw) do
      nil ->
        conn
        |> put_flash(:error, "Email or password is wrong")
        |> render(:new,
          form: Phoenix.Component.to_form(%{"email" => email, "password" => ""}, as: "u"),
          page_title: "Log in"
        )

      u ->
        conn
        |> configure_session(renew: true)
        |> put_session(:uid, u.id)
        |> redirect(to: ~p"/")
    end
  end

  def create(conn, _), do: redirect(conn, to: ~p"/login")

  def delete(conn, _params) do
    conn
    |> configure_session(drop: true)
    |> redirect(to: ~p"/login")
  end
end
