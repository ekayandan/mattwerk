defmodule Studio.BookingsTest do
  use Studio.DataCase

  alias Studio.Bookings
  alias Studio.Booking
  alias Studio.Repo

  describe "book/2" do
    test "books a class and broadcasts" do
      u = user()
      c = class()
      Studio.Schedule.sub()
      assert {:ok, b} = Bookings.book(u, c.id)
      assert b.user_id == u.id and b.class_id == c.id
      assert Booking.n(c.id) == 1
      assert_received {:class_changed, id} when id == c.id
    end

    test "schedules a reminder for a class more than a day away" do
      c = class(%{starts_at: at(3)})
      before = Studio.ReminderScheduler.cnt()
      {:ok, _b} = Bookings.book(user(), c.id)
      assert Studio.ReminderScheduler.cnt() == before + 1
    end

    test "full" do
      c = class(%{capacity: 1})
      booking(user(), c)
      assert {:error, :full} = Bookings.book(user(), c.id)
    end

    test "ignores cancelled bookings for capacity" do
      c = class(%{capacity: 1})
      booking(user(), c, %{cancelled: true, cancelled_at: Studio.Utils.now()})
      assert {:ok, _} = Bookings.book(user(), c.id)
    end

    test "already booked" do
      u = user()
      c = class()
      assert {:ok, _} = Bookings.book(u, c.id)
      assert {:error, :already_booked} = Bookings.book(u, c.id)
      assert Booking.n(c.id) == 1
    end

    test "can book again after cancelling" do
      u = user()
      c = class()
      {:ok, b} = Bookings.book(u, c.id)
      {:ok, _} = Bookings.cancel(u, b.id)
      assert {:ok, _} = Bookings.book(u, c.id)
    end

    test "the database rejects a second active booking of the same class" do
      u = user()
      c = class()
      booking(u, c)

      assert_raise Ecto.ConstraintError, ~r/bookings_user_class_active_index/, fn ->
        booking(u, c)
      end

      # cancelled duplicates are fine
      booking(u, c, %{cancelled: true})
      booking(u, c, %{cancelled: true})
    end

    test "started" do
      c = class(%{starts_at: at(-1)})
      assert {:error, :started} = Bookings.book(user(), c.id)
    end

    test "not open yet" do
      c = class(%{starts_at: at(20)})
      assert {:error, {:not_open, t}} = Bookings.book(user(), c.id)
      assert t == DateTime.add(c.starts_at, -14 * 86400, :second)
    end

    test "blocked after repeated late cancellations" do
      u = user()

      cs =
        for i <- 1..3 do
          c = class(%{starts_at: at(-i)})

          booking(u, c, %{
            cancelled: true,
            cancelled_at: DateTime.add(c.starts_at, -3600, :second)
          })

          c
        end

      latest = cs |> hd() |> Map.fetch!(:starts_at) |> DateTime.add(-3600, :second)
      c = class()

      assert {:error, {:blocked, t}} = Bookings.book(u, c.id)
      assert t == DateTime.add(latest, Application.get_env(:studio, :block_days) * 86400, :second)
    end

    test "unknown class" do
      assert {:error, :not_found} = Bookings.book(user(), 0)
    end
  end

  describe "cancel/2" do
    test "cancels own booking and broadcasts" do
      u = user()
      c = class()
      b = booking(u, c)
      Studio.Schedule.sub()
      assert {:ok, _} = Bookings.cancel(u, b.id)
      b = Repo.get(Booking, b.id)
      assert b.cancelled
      assert b.cancelled_at
      assert_received {:class_changed, id} when id == c.id
    end

    test "deletes the reminder" do
      u = user()
      c = class(%{starts_at: at(3)})
      {:ok, b} = Bookings.book(u, c.id)
      before = Studio.ReminderScheduler.cnt()
      assert {:ok, _} = Bookings.cancel(u, b.id)
      assert Studio.ReminderScheduler.cnt() == before - 1
    end

    test "another member's booking is untouched" do
      owner = user()
      c = class()
      b = booking(owner, c)
      Studio.Schedule.sub()
      assert {:error, :not_found} = Bookings.cancel(user(), b.id)
      refute Repo.get(Booking, b.id).cancelled
      refute_received {:class_changed, _}
    end

    test "unknown or already cancelled booking" do
      u = user()
      b = booking(u, class(), %{cancelled: true, cancelled_at: Studio.Utils.now()})
      assert {:error, :not_found} = Bookings.cancel(u, b.id)
      assert {:error, :not_found} = Bookings.cancel(u, 0)
    end
  end

  test "count/1 and mine/2 only see active bookings" do
    u = user()
    c = class()
    booking(u, c, %{cancelled: true, cancelled_at: Studio.Utils.now()})
    assert Bookings.count(c.id) == 0
    assert Bookings.mine(u, c.id) == nil
    b = booking(u, c)
    assert Bookings.count(c.id) == 1
    assert Bookings.mine(u, c.id).id == b.id
  end
end
