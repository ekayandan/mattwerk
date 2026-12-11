defmodule StudioWeb.Integration.WaitlistCapacityTest do
  # End-to-end scenario across two sessions (member + owner), driven through the
  # real LiveViews. Mirrors the manual test of the waiting list and capacity edits.
  use StudioWeb.ConnCase

  import Phoenix.LiveViewTest
  import Swoosh.TestAssertions

  alias Studio.Waitlist

  test "capacity changes notify the waiting list only when a spot is free", %{conn: conn} do
    c = class(%{capacity: 2})
    booking(user(), c)
    booking(user(), c)
    m = user()

    # Member joins the waiting list of the full class.
    {:ok, member, _html} = live(log_in(conn, m), ~p"/classes/#{c.id}")
    member |> element("#join-waitlist") |> render_click()
    assert Waitlist.on_list?(m, c.id)

    {:ok, owner, _html} = live(log_in(build_conn(), owner()), ~p"/admin/classes")

    set_capacity = fn n ->
      owner |> element("#r-#{c.id} a", "Edit") |> render_click()
      owner |> form("#f", %{"f" => %{"capacity" => "#{n}"}}) |> render_submit()
    end

    # Lower by one: more booked than mats, nobody is told.
    set_capacity.(1)
    assert_no_email_sent()

    # Back up by one: still full (2 booked, 2 mats), no spot to offer.
    set_capacity.(2)
    assert_no_email_sent()

    # Up again: one mat free, the member is told.
    set_capacity.(3)
    assert_email_sent(to: {m.name, m.email}, subject: "A spot opened: " <> c.title)

    # Up once more: another free mat, told again (no dedup in the first version).
    set_capacity.(4)
    assert_email_sent(to: {m.name, m.email}, subject: "A spot opened: " <> c.title)
    assert_no_email_sent()

    # The member is still on the list until they book.
    assert Waitlist.on_list?(m, c.id)
  end
end
