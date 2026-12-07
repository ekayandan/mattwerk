defmodule StudioWeb.BookingLiveTest do
  use StudioWeb.ConnCase

  import Phoenix.LiveViewTest
  import Ecto.Query

  alias Studio.Repo
  alias Studio.Booking

  test "shows the class", %{conn: conn} do
    c = class(%{title: "Yin Yoga", teacher: "Ines", capacity: 14})
    {:ok, _lv, html} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    assert html =~ "Yin Yoga"
    assert html =~ "Ines"
    assert html =~ "14 of 14 spots left"
  end

  test "books a class", %{conn: conn} do
    u = user()
    c = class()
    {:ok, lv, _html} = live(log_in(conn, u), ~p"/classes/#{c.id}")
    lv |> element("#book") |> render_click()
    assert [b] = Repo.all(from b in Booking, where: b.class_id == ^c.id)
    assert b.user_id == u.id
    assert render(lv) =~ "2 of 3 spots left"
  end

  test "cannot overbook a class", %{conn: conn} do
    c = class(%{capacity: 2})

    for _ <- 1..4 do
      {:ok, lv, _html} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
      render_hook(lv, "book", %{})
    end

    assert Repo.one(from b in Booking, where: b.class_id == ^c.id, select: count(b.id)) == 2
  end

  test "late", %{conn: conn} do
    u = user()

    f = fn i ->
      c = class(%{starts_at: at(-i)})
      booking(u, c, %{cancelled: true, cancelled_at: DateTime.add(c.starts_at, -3600, :second)})
    end

    f.(1)
    f.(2)
    c1 = class()
    {:ok, lv, _html} = live(log_in(conn, u), ~p"/classes/#{c1.id}")
    render_hook(lv, "book", %{})
    assert Repo.one(from b in Booking, where: b.class_id == ^c1.id, select: count(b.id)) == 1
    f.(3)
    c2 = class()
    {:ok, lv, _html} = live(log_in(conn, u), ~p"/classes/#{c2.id}")
    render_hook(lv, "book", %{})
    assert Repo.all(from b in Booking, where: b.class_id == ^c2.id) == []
  end

  test "cannot book a class that has started", %{conn: conn} do
    c = class(%{starts_at: at(-1)})
    {:ok, lv, html} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    assert html =~ "already started"
    render_hook(lv, "book", %{})
    assert Repo.all(from b in Booking, where: b.class_id == ^c.id) == []
  end

  test "cancel", %{conn: conn} do
    u = user()
    c = class()
    b = booking(u, c)
    {:ok, lv, _html} = live(log_in(conn, u), ~p"/classes/#{c.id}")
    lv |> element("#cancel") |> render_click()
    assert Repo.get(Booking, b.id).cancelled
    assert render(lv) =~ "3 of 3 spots left"
  end
end
