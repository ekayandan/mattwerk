defmodule Studio.WaitlistTest do
  use Studio.DataCase

  import Swoosh.TestAssertions

  alias Studio.Bookings
  alias Studio.Waitlist

  defp full_class(a \\ %{}) do
    c = class(Map.merge(%{capacity: 1}, a))
    holder = user()
    b = booking(holder, c)
    {c, holder, b}
  end

  describe "join/2 and leave/2" do
    test "joins a full class and broadcasts" do
      {c, _, _} = full_class()
      u = user()
      Studio.Schedule.sub()
      assert {:ok, _} = Waitlist.join(u, c.id)
      assert Waitlist.on_list?(u, c.id)
      assert_received {:class_changed, id} when id == c.id
    end

    test "refuses a class with a free spot" do
      c = class(%{capacity: 2})
      assert {:error, :not_full} = Waitlist.join(user(), c.id)
    end

    test "refuses a member who booked, a started class and a class not open yet" do
      {c, holder, _} = full_class()
      assert {:error, :already_booked} = Waitlist.join(holder, c.id)

      {s, _, _} = full_class(%{starts_at: at(-1)})
      assert {:error, :started} = Waitlist.join(user(), s.id)

      {f, _, _} = full_class(%{starts_at: at(20)})
      assert {:error, {:not_open, _}} = Waitlist.join(user(), f.id)
      assert {:error, :not_found} = Waitlist.join(user(), 0)
    end

    test "one entry per member and class" do
      {c, _, _} = full_class()
      u = user()
      assert {:ok, _} = Waitlist.join(u, c.id)
      assert {:error, :already_on_list} = Waitlist.join(u, c.id)
      assert length(Waitlist.list(c.id)) == 1
    end

    test "list is ordered by join time" do
      {c, _, _} = full_class()
      [a, b, d] = [user(), user(), user()]
      for u <- [b, a, d], do: Waitlist.join(u, c.id)
      assert Enum.map(Waitlist.list(c.id), & &1.user_id) == [b.id, a.id, d.id]
    end

    test "leave removes only the own entry" do
      {c, _, _} = full_class()
      [a, b] = [user(), user()]
      Waitlist.join(a, c.id)
      Waitlist.join(b, c.id)
      assert {:ok, :left} = Waitlist.leave(a, c.id)
      assert {:error, :not_found} = Waitlist.leave(a, c.id)
      assert Enum.map(Waitlist.list(c.id), & &1.user_id) == [b.id]
    end

    test "for_user lists upcoming entries only" do
      {c, _, _} = full_class()
      u = user()
      Waitlist.join(u, c.id)
      assert [{_, %{id: id}}] = Waitlist.for_user(u)
      assert id == c.id
    end
  end

  describe "booking" do
    test "booking removes the member from the list" do
      c = class(%{capacity: 1})
      holder = user()
      {:ok, hb} = Bookings.book(holder, c.id)
      u = user()
      {:ok, _} = Waitlist.join(u, c.id)
      {:ok, _} = Bookings.cancel(holder, hb.id)
      assert {:ok, _} = Bookings.book(u, c.id)
      refute Waitlist.on_list?(u, c.id)
    end
  end

  describe "notification on cancel" do
    test "everyone on the list is emailed, even with no_mail" do
      {c, holder, b} = full_class()
      [a, n] = [user(), user(%{no_mail: true})]
      Waitlist.join(a, c.id)
      Waitlist.join(n, c.id)
      assert {:ok, _} = Bookings.cancel(holder, b.id)
      assert_email_sent(to: {a.name, a.email}, subject: "A spot opened: " <> c.title)
      assert_email_sent(to: {n.name, n.email})
    end

    test "nobody is emailed when the list is empty or the class started" do
      {_, holder, b} = full_class()
      Bookings.cancel(holder, b.id)
      assert_no_email_sent()

      {s, h2, b2} = full_class(%{starts_at: at(-1)})
      Repo.insert!(%Studio.Waitlist.Entry{user_id: user().id, class_id: s.id})
      Bookings.cancel(h2, b2.id)
      assert_no_email_sent()
    end

    test "blocked members are not emailed" do
      {c, holder, b} = full_class()
      blocked = user()

      for _ <- 1..3 do
        k = class(%{starts_at: DateTime.add(Studio.Utils.now(), 3600)})

        booking(blocked, k, %{
          cancelled: true,
          cancelled_at: DateTime.add(Studio.Utils.now(), -60)
        })
      end

      assert Bookings.blocked_until(blocked)
      Waitlist.join(blocked, c.id)
      Bookings.cancel(holder, b.id)
      assert_no_email_sent()
    end

    test "a custom strategy decides who is told" do
      defmodule FirstOnly do
        @behaviour Studio.Waitlist.Strategy
        def recipients(_c, entries), do: Enum.take(entries, 1)
      end

      Application.put_env(:studio, :waitlist_strategy, FirstOnly)
      on_exit(fn -> Application.delete_env(:studio, :waitlist_strategy) end)

      {c, holder, b} = full_class()
      [a, d] = [user(), user()]
      Waitlist.join(a, c.id)
      Waitlist.join(d, c.id)
      Bookings.cancel(holder, b.id)
      assert_email_sent(to: {a.name, a.email})
      refute_email_sent(to: {d.name, d.email})
    end
  end
end
