defmodule Studio.Waitlist.Strategy do
  @moduledoc """
  Decides WHO is told when a mat opens. Entries come ordered by join time
  (oldest first) with `:user` preloaded. A tiered strategy (first X people,
  widening over time) is another module with this callback.
  """

  @callback recipients(class :: struct(), entries :: [struct()]) :: [struct()]
end

defmodule Studio.Waitlist.Strategy.Everyone do
  @behaviour Studio.Waitlist.Strategy

  @impl true
  def recipients(_class, entries), do: entries
end
