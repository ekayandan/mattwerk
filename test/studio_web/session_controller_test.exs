defmodule StudioWeb.SessionControllerTest do
  use StudioWeb.ConnCase

  test "login", %{conn: conn} do
    u = user()
    conn = post(conn, ~p"/login", %{"u" => %{"email" => u.email, "password" => "secret"}})
    assert redirected_to(conn) == ~p"/"
    assert get_session(conn, :uid) == u.id
  end

  test "wrong password", %{conn: conn} do
    u = user()
    conn = post(conn, ~p"/login", %{"u" => %{"email" => u.email, "password" => "nope"}})
    assert html_response(conn, 200) =~ "Email or password is wrong"
  end

  test "needs login", %{conn: conn} do
    assert redirected_to(get(conn, ~p"/")) == ~p"/login"
    assert redirected_to(get(conn, ~p"/bookings")) == ~p"/login"
  end

  test "members cannot open admin", %{conn: conn} do
    conn = conn |> log_in(user()) |> get(~p"/admin/classes")
    assert redirected_to(conn) == ~p"/"
  end
end
