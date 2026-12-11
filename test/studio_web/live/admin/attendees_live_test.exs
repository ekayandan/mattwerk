defmodule StudioWeb.Admin.AttendeesLiveTest do
  use StudioWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Studio.Repo
  alias Studio.Booking

  test "check in", %{conn: conn} do
    c = class()
    b = booking(user(%{name: "Mira Albers"}), c)
    booking(user(%{name: "Gone Away"}), c, %{cancelled: true, cancelled_at: at(0)})
    {:ok, lv, html} = live(log_in(conn, owner()), ~p"/admin/classes/#{c.id}")
    assert html =~ "Mira Albers"
    assert html =~ "1 of 3"
    lv |> element("#b-#{b.id} button") |> render_click()
    assert Repo.get(Booking, b.id).checked_in_at
    assert lv |> element("#n") |> render() =~ ">1<"
    lv |> element("#b-#{b.id} button") |> render_click()
    assert Repo.get(Booking, b.id).checked_in_at == nil
  end

  test "shows how many bookings came from the waiting list", %{conn: conn} do
    c = class(%{capacity: 2})
    booking(user(), c)
    booking(user(), c, %{from_waitlist: true})
    {:ok, lv, _} = live(log_in(conn, owner()), ~p"/admin/classes/#{c.id}")
    assert lv |> element("#fw") |> render() =~ ">1<"
  end
end
