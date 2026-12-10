defmodule Studio.ScheduleTest do
  use Studio.DataCase

  alias Studio.Schedule
  alias Studio.Schedule.Class

  test "conv" do
    assert Schedule.conv(~D[2027-01-11], ~T[18:00:00]) == ~U[2027-01-11 17:00:00Z]
    assert Schedule.conv(~D[2027-07-12], ~T[18:00:00]) == ~U[2027-07-12 16:00:00Z]
    assert Schedule.conv(~D[2027-03-28], ~T[02:30:00]) == ~U[2027-03-28 01:00:00Z]
    assert Schedule.conv(~D[2027-10-31], ~T[02:30:00]) == ~U[2027-10-31 00:30:00Z]
  end

  test "ws" do
    assert Schedule.ws(~D[2027-01-14]) == ~D[2027-01-11]
    assert Schedule.ws(~D[2027-01-11]) == ~D[2027-01-11]
    assert Schedule.ws(~D[2027-01-17]) == ~D[2027-01-11]
  end

  test "wk" do
    c2 = class(%{title: "Late", starts_at: ~U[2027-01-13 18:45:00Z]})
    c1 = class(%{title: "Early", starts_at: ~U[2027-01-11 06:00:00Z]})
    class(%{starts_at: ~U[2027-01-10 22:59:59Z]})
    class(%{starts_at: ~U[2027-01-17 23:00:00Z]})
    c3 = class(%{starts_at: ~U[2027-01-17 22:30:00Z]})
    c0 = class(%{starts_at: ~U[2027-01-10 23:30:00Z]})

    assert Enum.map(Schedule.wk(~D[2027-01-14]), & &1.id) == [c0.id, c1.id, c2.id, c3.id]
  end

  test "counts the bookings of each class" do
    c1 = class(%{starts_at: ~U[2027-01-13 17:00:00Z], capacity: 3})
    c2 = class(%{starts_at: ~U[2027-01-14 17:00:00Z], capacity: 3})
    booking(user(), c1)
    booking(user(), c1)

    assert [a, b] = Schedule.wk(~D[2027-01-11])
    assert {a.id, a.booked} == {c1.id, 2}
    assert {b.id, b.booked} == {c2.id, 0}
  end

  test "does not count cancelled bookings" do
    c1 = class(%{starts_at: ~U[2027-01-13 17:00:00Z], capacity: 3})
    c2 = class(%{starts_at: ~U[2027-01-14 17:00:00Z], capacity: 3})
    booking(user(), c1)
    booking(user(), c1, %{cancelled: true, cancelled_at: Studio.Utils.now()})
    booking(user(), c2, %{cancelled: true, cancelled_at: Studio.Utils.now()})

    assert [a, b] = Schedule.wk(~D[2027-01-11])
    assert {a.id, a.booked} == {c1.id, 1}
    assert {b.id, b.booked} == {c2.id, 0}
  end

  test "wk :g" do
    c1 = class(%{starts_at: ~U[2027-01-11 17:00:00Z]})
    c2 = class(%{starts_at: ~U[2027-01-11 22:30:00Z]})
    c3 = class(%{starts_at: ~U[2027-01-11 23:30:00Z]})

    assert [{~D[2027-01-11], [a, b]}, {~D[2027-01-12], [c]}] = Schedule.wk(~D[2027-01-11], :g)
    assert [a.id, b.id, c.id] == [c1.id, c2.id, c3.id]
  end

  test "left, full, chk" do
    assert Schedule.left(%Class{capacity: 14, booked: 9}) == 5
    assert Schedule.left(%Class{capacity: 14, booked: 14}) == 0
    assert Schedule.left(%Class{capacity: 14, booked: 15}) == 0
    refute Schedule.full(%Class{capacity: 14, booked: 13})
    assert Schedule.full(%Class{capacity: 14, booked: 14})
    c = %Class{starts_at: ~U[2027-01-11 17:00:00Z]}
    refute Schedule.chk(c, ~U[2027-01-11 16:59:59Z])
    assert Schedule.chk(c, ~U[2027-01-11 17:00:00Z])
  end

  test "ins upd del" do
    a = %{
      title: "Yin Yoga",
      teacher: "Ines",
      starts_at: ~U[2027-01-11 18:45:00Z],
      duration: 75,
      capacity: 14
    }

    assert {:error, cs} = Schedule.ins(%{})
    assert %{title: _, teacher: _, starts_at: _, capacity: _} = errors_on(cs)
    assert {:error, cs} = Schedule.ins(%{a | capacity: 0})
    assert %{capacity: ["must be greater than 0"]} = errors_on(cs)
    assert {:ok, c} = Schedule.ins(a)
    assert c.title == "Yin Yoga"
    assert {:ok, %Class{capacity: 16}} = Schedule.upd(c, %{capacity: 16})
    assert {:ok, _} = Schedule.del(c)
    assert Schedule.get(c.id) == nil
    assert Schedule.get("x") == nil
  end

  test "pub" do
    :ok = Schedule.sub()
    Schedule.pub(42)
    assert_receive {:class_changed, 42}
  end
end
