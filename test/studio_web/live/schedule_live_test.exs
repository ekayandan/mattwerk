defmodule StudioWeb.ScheduleLiveTest do
  use StudioWeb.ConnCase

  import Phoenix.LiveViewTest

  test "shows this week", %{conn: conn} do
    c = class(%{title: "Power Yoga", starts_at: noon()})
    {:ok, _lv, html} = live(log_in(conn, user()), ~p"/")
    assert html =~ "Power Yoga"
    assert html =~ "c-#{c.id}"
  end

  test "spots left and full", %{conn: conn} do
    d = Studio.Schedule.td() |> Date.add(7) |> Date.to_iso8601()
    a = class(%{title: "AAA", starts_at: at(7), capacity: 2})
    b = class(%{title: "BBB", starts_at: at(7), capacity: 2})
    booking(user(), a)
    booking(user(), b)
    booking(user(), b)
    {:ok, lv, _html} = live(log_in(conn, user()), ~p"/?d=#{d}")
    assert lv |> element("#c-#{a.id}") |> render() =~ "1 spot left"
    assert lv |> element("#c-#{b.id}") |> render() =~ "Full"
  end

  test "updates live", %{conn: conn} do
    d = Studio.Schedule.td() |> Date.add(7) |> Date.to_iso8601()
    a = class(%{starts_at: at(7), capacity: 2})
    {:ok, lv, _html} = live(log_in(conn, user()), ~p"/?d=#{d}")
    assert lv |> element("#c-#{a.id}") |> render() =~ "2 spots left"
    booking(user(), a)
    Studio.Schedule.pub(a.id)
    assert lv |> element("#c-#{a.id}") |> render() =~ "1 spot left"
  end

  test "updates live after a cancel", %{conn: conn} do
    d = Studio.Schedule.td() |> Date.add(7) |> Date.to_iso8601()
    a = class(%{starts_at: at(7), capacity: 2})
    b = booking(user(), a)
    {:ok, lv, _html} = live(log_in(conn, user()), ~p"/?d=#{d}")
    assert lv |> element("#c-#{a.id}") |> render() =~ "1 spot left"

    b
    |> Ecto.Changeset.change(%{cancelled: true, cancelled_at: Studio.Utils.now()})
    |> Studio.Repo.update!()

    Studio.Schedule.pub(a.id)
    assert lv |> element("#c-#{a.id}") |> render() =~ "2 spots left"
  end

  test "marks classes the user booked", %{conn: conn} do
    d = Studio.Schedule.td() |> Date.add(7) |> Date.to_iso8601()
    u = user()
    a = class(%{starts_at: at(7), capacity: 2})
    b = class(%{starts_at: at(7), capacity: 2})
    booking(u, a)
    booking(user(), b)
    {:ok, lv, _html} = live(log_in(conn, u), ~p"/?d=#{d}")
    assert lv |> element("#c-#{a.id}") |> render() =~ "Booked"
    refute lv |> element("#c-#{a.id}") |> render() =~ "spot"
    refute lv |> element("#c-#{b.id}") |> render() =~ "Booked"
    assert lv |> element("#c-#{b.id}") |> render() =~ "1 spot left"
  end

  test "booked badge updates live after a cancel", %{conn: conn} do
    d = Studio.Schedule.td() |> Date.add(7) |> Date.to_iso8601()
    u = user()
    a = class(%{starts_at: at(7), capacity: 2})
    b = booking(u, a)
    {:ok, lv, _html} = live(log_in(conn, u), ~p"/?d=#{d}")
    assert lv |> element("#c-#{a.id}") |> render() =~ "Booked"

    b
    |> Ecto.Changeset.change(%{cancelled: true, cancelled_at: Studio.Utils.now()})
    |> Studio.Repo.update!()

    Studio.Schedule.pub(a.id)
    refute lv |> element("#c-#{a.id}") |> render() =~ "Booked"
    assert lv |> element("#c-#{a.id}") |> render() =~ "2 spots left"
  end
end
