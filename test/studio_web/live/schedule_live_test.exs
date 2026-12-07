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
end
