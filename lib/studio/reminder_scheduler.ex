defmodule Studio.ReminderScheduler do
  use GenServer

  import Swoosh.Email

  alias Studio.Repo
  alias Studio.Booking
  alias Studio.Mailer
  alias Studio.Utils

  def start_link(_), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)

  def add(bid, at), do: GenServer.cast(__MODULE__, {:add, bid, at})
  def del(bid), do: GenServer.cast(__MODULE__, {:del, bid})
  def cnt, do: GenServer.call(__MODULE__, :cnt)

  def init(s), do: {:ok, s}

  def handle_cast({:add, bid, at}, s) do
    ms = (DateTime.diff(at, DateTime.utc_now()) - 86400) * 1000

    if ms > 0 do
      r = Process.send_after(self(), {:go, bid}, ms)
      {:noreply, Map.put(s, bid, r)}
    else
      {:noreply, s}
    end
  end

  def handle_cast({:del, bid}, s) do
    case Map.get(s, bid) do
      nil ->
        {:noreply, s}

      r ->
        Process.cancel_timer(r)
        {:noreply, Map.delete(s, bid)}
    end
  end

  def handle_call(:cnt, _from, s), do: {:reply, map_size(s), s}

  def handle_info({:go, bid}, s) do
    b = Repo.get(Booking, bid)

    if b != nil && b.cancelled != true do
      b = Repo.preload(b, [:user, :class])

      if b.user.no_mail != true do
        new()
        |> to({b.user.name, b.user.email})
        |> from(Application.get_env(:studio, :mail_from))
        |> subject("Tomorrow: " <> b.class.title)
        |> text_body(
          "Hi " <>
            Studio.User.first(b.user) <>
            ",\n\nsee you tomorrow at " <>
            Utils.f(b.class.starts_at, :t) <>
            " for " <>
            b.class.title <>
            " with " <>
            b.class.teacher <>
            ".\n\nIf you can't make it, please cancel in the app so someone else can take your spot. " <>
            "Cancelling less than 3 hours before class counts as a late cancellation. " <>
            "After 3 late cancellations in 4 weeks, booking is paused for a week.\n\n" <>
            Application.get_env(:studio, :name) <> "\n"
        )
        |> Mailer.deliver()
      end
    end

    {:noreply, Map.delete(s, bid)}
  end

  def handle_info(_, s), do: {:noreply, s}
end
