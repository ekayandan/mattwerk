defmodule StudioWeb.Admin.ClassEditorLiveTest do
  use StudioWeb.ConnCase

  import Phoenix.LiveViewTest
  import Ecto.Query

  alias Studio.Repo
  alias Studio.Schedule.Class

  @f %{
    "title" => "Test Flow",
    "teacher" => "Ines",
    "date" => "2027-01-11",
    "time" => "18:00",
    "duration" => "60",
    "capacity" => "10",
    "rep" => "1"
  }

  test "create", %{conn: conn} do
    {:ok, lv, _html} = live(log_in(conn, owner()), ~p"/admin/classes")
    lv |> form("#f", %{"f" => @f}) |> render_submit()
    assert [c] = Repo.all(from c in Class, where: c.title == "Test Flow")
    assert c.starts_at == ~U[2027-01-11 17:00:00Z]
    assert c.capacity == 10
    assert c.teacher == "Ines"
  end

  test "repeat weekly", %{conn: conn} do
    {:ok, lv, _html} = live(log_in(conn, owner()), ~p"/admin/classes")
    lv |> form("#f", %{"f" => Map.put(@f, "rep", "4")}) |> render_submit()
    l = Repo.all(from c in Class, where: c.title == "Test Flow", order_by: c.starts_at)
    assert length(l) == 4

    assert Enum.map(l, & &1.starts_at) == [
             ~U[2027-01-11 17:00:00Z],
             ~U[2027-01-18 17:00:00Z],
             ~U[2027-01-25 17:00:00Z],
             ~U[2027-02-01 17:00:00Z]
           ]
  end

  test "errors", %{conn: conn} do
    {:ok, lv, _html} = live(log_in(conn, owner()), ~p"/admin/classes")

    html =
      lv
      |> form("#f", %{"f" => Map.merge(@f, %{"title" => "", "capacity" => "0"})})
      |> render_submit()

    assert html =~ "Title is missing"
    assert html =~ "Capacity must be at least 1"
    assert Repo.all(Class) == []
  end

  test "edit and delete", %{conn: conn} do
    c = class(%{title: "Old", starts_at: noon()})
    {:ok, lv, _html} = live(log_in(conn, owner()), ~p"/admin/classes")
    lv |> element("#r-#{c.id} a", "Edit") |> render_click()
    lv |> form("#f", %{"f" => %{"title" => "New"}}) |> render_submit()
    assert Repo.get(Class, c.id).title == "New"
    lv |> element("#r-#{c.id} a", "Delete") |> render_click()
    assert Repo.get(Class, c.id) == nil
  end

  test "raising capacity emails the waiting list", %{conn: conn} do
    c = class(%{capacity: 1})
    booking(user(), c)
    w = user()
    {:ok, _} = Studio.Waitlist.join(w, c.id)
    {:ok, lv, _html} = live(log_in(conn, owner()), ~p"/admin/classes")
    lv |> element("#r-#{c.id} a", "Edit") |> render_click()
    lv |> form("#f", %{"f" => %{"title" => "Renamed"}}) |> render_submit()
    Swoosh.TestAssertions.assert_no_email_sent()
    lv |> element("#r-#{c.id} a", "Edit") |> render_click()
    lv |> form("#f", %{"f" => %{"capacity" => "2"}}) |> render_submit()
    Swoosh.TestAssertions.assert_email_sent(to: {w.name, w.email})
  end
end
