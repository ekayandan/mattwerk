defmodule Studio.Notifier.Email do
  @behaviour Studio.Notifier

  import Swoosh.Email

  alias Studio.Mailer
  alias Studio.Utils

  @impl true
  def spot_opened(user, class) do
    url = StudioWeb.Endpoint.url() <> "/classes/#{class.id}"

    email =
      new()
      |> to({user.name, user.email})
      |> from(Application.get_env(:studio, :mail_from))
      |> subject("A spot opened: " <> class.title)
      |> text_body(
        "Hi " <>
          Studio.User.first(user) <>
          ",\n\na mat just opened up in " <>
          class.title <>
          " on " <>
          Utils.f(class.starts_at, :dd) <>
          " at " <>
          Utils.f(class.starts_at, :t) <>
          ".\n\nSpots go to whoever books first: " <>
          url <>
          "\n\nYou stay on the waiting list until you book or leave it.\n\n" <>
          Application.get_env(:studio, :name) <> "\n"
      )

    case Mailer.deliver(email) do
      {:ok, _} -> :ok
      {:error, e} -> {:error, e}
    end
  end
end
