defmodule StudioWeb.WaitlistLiveTest do
  use StudioWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Studio.Waitlist

  defp full_class do
    c = class(%{capacity: 1})
    h = user()
    b = booking(h, c)
    {c, h, b}
  end

  test "join and leave on the class page", %{conn: conn} do
    {c, _, _} = full_class()
    u = user()
    {:ok, lv, html} = live(log_in(conn, u), ~p"/classes/#{c.id}")
    assert html =~ "Join waiting list"
    html = lv |> element("#join-waitlist") |> render_click()
    assert html =~ "You&#39;re on the waiting list"
    assert Waitlist.on_list?(u, c.id)
    html = lv |> element("#leave-waitlist") |> render_click()
    assert html =~ "Join waiting list"
    refute Waitlist.on_list?(u, c.id)
  end

  test "no join button when a spot is free", %{conn: conn} do
    c = class(%{capacity: 2})
    {:ok, _lv, html} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    refute html =~ "Join waiting list"
  end

  test "losing the race offers the waiting list", %{conn: conn} do
    c = class(%{capacity: 1})
    u = user()
    {:ok, lv, html} = live(log_in(conn, u), ~p"/classes/#{c.id}")
    assert html =~ "id=\"book\""
    booking(user(), c)
    html = render_click(lv, "book")
    assert html =~ "just filled up"
    assert html =~ "Join waiting list"
  end

  test "page updates live when a spot opens", %{conn: conn} do
    {c, h, b} = full_class()
    u = user()
    Waitlist.join(u, c.id)
    {:ok, lv, html} = live(log_in(conn, u), ~p"/classes/#{c.id}")
    assert html =~ "id=\"waiting\""
    {:ok, _} = Studio.Bookings.cancel(h, b.id)
    assert render(lv) =~ "a spot is open"
  end

  test "booking from the list clears it", %{conn: conn} do
    {c, h, b} = full_class()
    u = user()
    Waitlist.join(u, c.id)
    {:ok, lv, _} = live(log_in(conn, u), ~p"/classes/#{c.id}")
    Studio.Bookings.cancel(h, b.id)
    html = lv |> element("#book") |> render_click()
    assert html =~ "Class booked"
    refute Waitlist.on_list?(u, c.id)
  end

  test "my bookings shows and leaves the waiting list", %{conn: conn} do
    {c, _, _} = full_class()
    u = user()
    Waitlist.join(u, c.id)
    {:ok, lv, html} = live(log_in(conn, u), ~p"/bookings")
    assert html =~ "On the waiting list"
    lv |> element("#wl button") |> render_click()
    refute render(lv) =~ "On the waiting list"
    refute Waitlist.on_list?(u, c.id)
  end

  test "owner sees the waiting list", %{conn: conn} do
    {c, _, _} = full_class()
    u = user(%{name: "Waiting Wanda"})
    Waitlist.join(u, c.id)
    {:ok, _lv, html} = live(log_in(conn, owner()), ~p"/admin/classes/#{c.id}")
    assert html =~ "Waiting list"
    assert html =~ "Waiting Wanda"
  end

  test "joining the waiting list after booking says you already booked", %{conn: conn} do
    {c, holder, _} = full_class()
    {:ok, lv, _} = live(log_in(conn, holder), ~p"/classes/#{c.id}")
    html = render_hook(lv, "join_waitlist", %{})
    assert html =~ "You already booked this class."
    refute Waitlist.on_list?(holder, c.id)
  end
end
