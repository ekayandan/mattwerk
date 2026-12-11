defmodule Studio.BookingsConcurrencyTest do
  # Row locks only work across separate connections. In the sandbox's shared mode every
  # process uses one connection, so the tasks would be serialised and the test would pass
  # even without the lock. Here the sandbox is switched to :auto instead: rows are really
  # committed, each task gets its own connection, and we clean up by hand.
  use ExUnit.Case, async: false

  import Studio.Fixtures

  alias Ecto.Adapters.SQL.Sandbox
  alias Studio.Booking
  alias Studio.Bookings
  alias Studio.Repo

  setup do
    Sandbox.mode(Repo, :auto)

    on_exit(fn ->
      Sandbox.mode(Repo, :auto)
      Repo.delete_all(Booking)
      Repo.delete_all(Studio.Schedule.Class)
      Repo.delete_all(Studio.User)
      Sandbox.mode(Repo, :manual)
    end)
  end

  defp race(calls) do
    calls
    |> Enum.map(fn f -> Task.async(f) end)
    |> Task.await_many(15_000)
  end

  defp active(c), do: Booking.n(c.id)

  test "30 members racing for the last mat: exactly one gets it" do
    c = class(%{capacity: 5})
    for _ <- 1..4, do: booking(user(), c)
    users = for _ <- 1..30, do: user()

    results = race(for u <- users, do: fn -> Bookings.book(u, c.id) end)

    assert Enum.count(results, &match?({:ok, _}, &1)) == 1
    assert Enum.count(results, &(&1 == {:error, :full})) == 29
    assert active(c) == 5
  end

  test "never exceeds capacity with several spots and many contenders" do
    c = class(%{capacity: 4})
    users = for _ <- 1..40, do: user()

    results = race(for u <- users, do: fn -> Bookings.book(u, c.id) end)

    assert Enum.count(results, &match?({:ok, _}, &1)) == 4
    assert Enum.all?(results, &(match?({:ok, _}, &1) or &1 == {:error, :full}))
    assert active(c) == 4
  end

  test "one member firing many parallel requests gets exactly one booking" do
    c = class(%{capacity: 10})
    u = user()

    results = race(for _ <- 1..15, do: fn -> Bookings.book(u, c.id) end)

    assert Enum.count(results, &match?({:ok, _}, &1)) == 1
    assert Enum.count(results, &(&1 == {:error, :already_booked})) == 14
    assert active(c) == 1
  end

  test "a losing request sends no broadcast and no reminder" do
    c = class(%{capacity: 1, starts_at: at(3)})
    booking(user(), c)
    Studio.Schedule.sub()
    before = Studio.ReminderScheduler.cnt()

    assert {:error, :full} = Bookings.book(user(), c.id)
    refute_received {:class_changed, _}
    assert Studio.ReminderScheduler.cnt() == before
  end
end
