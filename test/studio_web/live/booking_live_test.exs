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

  test "shows the booked state", %{conn: conn} do
    u = user()
    c = class()
    booking(u, c)
    {:ok, lv, html} = live(log_in(conn, u), ~p"/classes/#{c.id}")
    assert html =~ "Class booked"
    assert html =~ Studio.Utils.f(c.starts_at, :dd)
    assert has_element?(lv, "#cancel")
    refute has_element?(lv, "#book")
  end

  test "shows the book button when not booked", %{conn: conn} do
    c = class()
    {:ok, lv, html} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    assert has_element?(lv, "#book")
    refute html =~ "Class booked"
  end

  test "booking flashes and pushes the booked event", %{conn: conn} do
    c = class()
    {:ok, lv, _html} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    lv |> element("#book") |> render_click()
    assert_push_event(lv, "booked", %{})
    html = render(lv)
    assert html =~ "Class booked."
    assert html =~ "Class booked"
  end

  test "cancelling flashes", %{conn: conn} do
    u = user()
    c = class()
    booking(u, c)
    {:ok, lv, _html} = live(log_in(conn, u), ~p"/classes/#{c.id}")
    lv |> element("#cancel") |> render_click()
    assert render(lv) =~ "Booking cancelled."
  end

  test "says when the class is full", %{conn: conn} do
    c = class(%{capacity: 1})
    {:ok, lv, _html} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    booking(user(), c)
    assert render_hook(lv, "book", %{}) =~ "this class just filled up"
  end

  test "says when the member already has a spot", %{conn: conn} do
    u = user()
    c = class()
    {:ok, lv, _html} = live(log_in(conn, u), ~p"/classes/#{c.id}")
    booking(u, c)
    assert render_hook(lv, "book", %{}) =~ "already have a spot"
  end

  test "says when booking is not open yet", %{conn: conn} do
    c = class(%{starts_at: at(20)})
    {:ok, lv, _html} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    opens = Studio.Utils.f(DateTime.add(c.starts_at, -14 * 86400, :second), :d)
    html = render_hook(lv, "book", %{})
    assert html =~ "not open yet"
    assert html =~ opens
  end

  test "says when the class has started", %{conn: conn} do
    c = class(%{starts_at: at(-1)})
    {:ok, lv, _html} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    assert render_hook(lv, "book", %{}) =~ "already started"
  end

  test "says when booking is blocked after late cancellations", %{conn: conn} do
    u = user()

    cs =
      for i <- 1..3 do
        c = class(%{starts_at: at(-i)})
        booking(u, c, %{cancelled: true, cancelled_at: DateTime.add(c.starts_at, -3600, :second)})
        c
      end

    ends =
      cs
      |> hd()
      |> Map.fetch!(:starts_at)
      |> DateTime.add(-3600 + Application.get_env(:studio, :block_days) * 86400, :second)
      |> Studio.Utils.f(:d)

    c = class()
    {:ok, lv, _html} = live(log_in(conn, u), ~p"/classes/#{c.id}")
    html = render_hook(lv, "book", %{})
    assert html =~ "late cancellations"
    assert html =~ ends
  end

  test "cannot cancel another member's booking", %{conn: conn} do
    c = class()
    other = booking(user(), c)
    {:ok, lv, _html} = live(log_in(conn, user()), ~p"/classes/#{c.id}")
    html = render_hook(lv, "cancel", %{"id" => other.id})
    refute Repo.get(Booking, other.id).cancelled
    assert html =~ "could not be cancelled"
  end
end
