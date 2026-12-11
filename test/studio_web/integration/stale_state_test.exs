defmodule StudioWeb.Integration.StaleStateTest do
  # The class page and My bookings must never keep acting on an old state.
  # Each test changes data "behind" an open page, either with a broadcast
  # (another member, the owner) or without one (a missed update), then checks
  # that the page shows the current state after the update or after the
  # member's next action fails.
  use StudioWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Studio.Repo
  alias Studio.Booking
  alias Studio.Waitlist
  alias Studio.Schedule.Class

  defp full_class(cap \\ 1) do
    c = class(%{capacity: cap})
    for _ <- 1..cap, do: booking(user(), c)
    c
  end

  # Change capacity directly, optionally without telling open pages.
  defp set_capacity(c, n, broadcast?) do
    Repo.update!(Ecto.Changeset.change(Repo.get!(Class, c.id), capacity: n))
    if broadcast?, do: Studio.Schedule.pub(c.id)
  end

  test "owner raises capacity: waiting member sees the free spot live, then leaves the list",
       %{conn: conn} do
    c = full_class(2)
    m = user()
    {:ok, lv, _} = live(log_in(conn, m), ~p"/classes/#{c.id}")
    lv |> element("#join-waitlist") |> render_click()

    {:ok, owner, _} = live(log_in(build_conn(), owner()), ~p"/admin/classes")
    owner |> element("#r-#{c.id} a", "Edit") |> render_click()
    owner |> form("#f", %{"f" => %{"capacity" => "3"}}) |> render_submit()

    assert render(lv) =~ "1 of 3 spots left"

    html = lv |> element("#leave-waitlist") |> render_click()
    assert html =~ "1 of 3 spots left"
    refute Waitlist.on_list?(m, c.id)
    assert has_element?(lv, "#book[phx-click=book]")
  end

  test "join on a page that missed a capacity change: error, then the page offers booking",
       %{conn: conn} do
    c = full_class()
    {:ok, lv, _} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    set_capacity(c, 2, false)

    html = lv |> element("#join-waitlist") |> render_click()
    assert html =~ "There is a free spot now"
    assert html =~ "1 of 2 spots left"
    assert has_element?(lv, "#book[phx-click=book]")
    refute has_element?(lv, "#join-waitlist")
  end

  test "book on a page that missed the class filling up: error, then the page offers the list",
       %{conn: conn} do
    c = class(%{capacity: 1})
    {:ok, lv, _} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    Repo.insert!(%Booking{user_id: user().id, class_id: c.id})

    html = lv |> element("#book") |> render_click()
    assert html =~ "just filled up"
    assert html =~ "Full"
    assert has_element?(lv, "#join-waitlist")
  end

  test "cancel a booking already cancelled elsewhere: error, then the booked state is gone",
       %{conn: conn} do
    u = user()
    c = class()
    b = booking(u, c)
    {:ok, lv, _} = live(log_in(conn, u), ~p"/classes/#{c.id}")
    Repo.update!(Ecto.Changeset.change(b, cancelled: true))

    html = lv |> element("#cancel") |> render_click()
    assert html =~ "could not be cancelled"
    refute has_element?(lv, "#booked")
    assert has_element?(lv, "#book[phx-click=book]")
  end

  test "class page follows capacity changes from the owner", %{conn: conn} do
    c = full_class()
    {:ok, lv, _} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    assert has_element?(lv, "#join-waitlist")
    set_capacity(c, 3, true)
    assert render(lv) =~ "2 of 3 spots left"
    refute has_element?(lv, "#join-waitlist")
  end

  test "class deleted while open: member is sent back to the schedule", %{conn: conn} do
    c = class()
    {:ok, lv, _} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    Repo.delete!(Repo.get!(Class, c.id))
    Studio.Schedule.pub(c.id)
    assert_redirect(lv, "/")
  end

  test "My bookings: cancelling a booking cancelled elsewhere drops it from the list",
       %{conn: conn} do
    u = user()
    b = booking(u, class())
    {:ok, lv, _} = live(log_in(conn, u), ~p"/bookings")
    assert has_element?(lv, "#b-#{b.id}")
    Repo.update!(Ecto.Changeset.change(b, cancelled: true))

    html = lv |> element("#b-#{b.id} button", "Cancel") |> render_click()
    assert html =~ "could not be cancelled"
    refute has_element?(lv, "#b-#{b.id}")
  end

  test "My bookings updates live when a booking is cancelled in another tab", %{conn: conn} do
    u = user()
    c = class()
    b = booking(u, c)
    {:ok, lv, _} = live(log_in(conn, u), ~p"/bookings")
    {:ok, other_tab, _} = live(log_in(build_conn(), u), ~p"/classes/#{c.id}")
    other_tab |> element("#cancel") |> render_click()
    refute has_element?(lv, "#b-#{b.id}")
  end
end
