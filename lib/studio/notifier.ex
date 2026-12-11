defmodule Studio.Notifier do
  @moduledoc """
  Decides HOW a member is told something. Each channel implements this
  behaviour; channels are listed in `config :studio, :notifiers`.
  """

  @callback spot_opened(user :: struct(), class :: struct()) :: :ok | {:error, term()}

  def spot_opened(user, class) do
    notifiers = Application.get_env(:studio, :notifiers, [Studio.Notifier.Email])

    results = Enum.map(notifiers, & &1.spot_opened(user, class))
    if Enum.all?(results, &(&1 == :ok)), do: :ok, else: {:error, :delivery_failed}
  end
end
