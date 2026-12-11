defmodule StudioWeb.MyBookingsLiveTest do
  use StudioWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Studio.Repo
  alias Studio.Booking

  test "lists my bookings", %{conn: conn} do
    u = user()
    booking(u, class(%{title: "Mine"}))
    booking(user(), class(%{title: "Other"}))
    {:ok, _lv, html} = live(log_in(conn, u), ~p"/bookings")
    assert html =~ "Mine"
    refute html =~ "Other"
  end

  test "cancel", %{conn: conn} do
    u = user()
    b = booking(u, class())
    {:ok, lv, _html} = live(log_in(conn, u), ~p"/bookings")
    lv |> element("#b-#{b.id} button") |> render_click()
    b = Repo.get(Booking, b.id)
    assert b.cancelled
    assert b.cancelled_at
    assert render(lv) =~ "Nothing booked"
  end

  test "past", %{conn: conn} do
    u = user()
    booking(u, class(%{title: "Was there", starts_at: at(-2)}), %{checked_in_at: at(-2)})
    booking(u, class(%{title: "Was not", starts_at: at(-3)}))
    {:ok, _lv, html} = live(log_in(conn, u), ~p"/bookings")
    assert html =~ "Attended"
    assert html =~ "Missed"
  end

  test "cannot cancel another member's booking", %{conn: conn} do
    other = booking(user(), class())
    {:ok, lv, _html} = live(log_in(conn, user()), ~p"/bookings")
    html = render_hook(lv, "cancel", %{"id" => other.id})
    refute Repo.get(Booking, other.id).cancelled
    assert html =~ "could not be cancelled"
  end

  test "the reminder email toggle flips no_mail and back", %{conn: conn} do
    u = user()
    {:ok, lv, _} = live(log_in(conn, u), ~p"/bookings")
    lv |> element("#nm input") |> render_click()
    assert Repo.get(Studio.User, u.id).no_mail == true
    lv |> element("#nm input") |> render_click()
    assert Repo.get(Studio.User, u.id).no_mail == false
  end
end
