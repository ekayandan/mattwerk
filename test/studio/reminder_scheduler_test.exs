defmodule Studio.ReminderSchedulerTest do
  use Studio.DataCase

  alias Studio.ReminderScheduler

  test "add and del" do
    n = ReminderScheduler.cnt()
    ReminderScheduler.add(-1, at(3))
    assert ReminderScheduler.cnt() == n + 1
    ReminderScheduler.del(-1)
    assert ReminderScheduler.cnt() == n
  end

  test "nm" do
    c = class(%{starts_at: at(1)})
    b1 = booking(user(), c)
    b2 = booking(user(%{no_mail: true}), c)
    ReminderScheduler.handle_info({:go, b1.id}, %{})
    assert_received {:email, _}
    ReminderScheduler.handle_info({:go, b2.id}, %{})
    refute_received {:email, _}
  end

  test "no timer when the class is tomorrow" do
    n = ReminderScheduler.cnt()
    ReminderScheduler.add(-2, DateTime.add(DateTime.utc_now(), 3600, :second))
    assert ReminderScheduler.cnt() == n
  end
end
