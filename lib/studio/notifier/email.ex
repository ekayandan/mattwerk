defmodule Studio.Notifier.Email do
  @behaviour Studio.Notifier

  import Swoosh.Email

  alias Studio.Mailer
  alias Studio.Utils

  @impl true
  def spot_opened(user, class) do
    url = StudioWeb.Endpoint.url() <> "/classes/#{class.id}"
    first = Studio.User.first(user)
    day = Utils.f(class.starts_at, :dd)
    time = Utils.f(class.starts_at, :t)
    studio = Application.get_env(:studio, :name)

    email =
      new()
      |> to({user.name, user.email})
      |> from(Application.get_env(:studio, :mail_from))
      |> subject("A spot opened: " <> class.title)
      |> text_body(
        "Hi #{first},\n\na mat just opened up in #{class.title} on #{day} at #{time}.\n\n" <>
          "Hurry up and book it to make sure you get the mat! " <>
          "Spots go to whoever books first: #{url}\n\n" <>
          "You stay on the waiting list until you book or leave it.\n\n#{studio}\n"
      )
      |> html_body("""
      <p>Hi #{h(first)},</p>
      <p>a mat just opened up in <strong>#{h(class.title)}</strong> on #{day} at #{time}.</p>
      <p>Hurry up to make sure you get the mat! Spots go to whoever books first.
      <a href="#{url}">Book it now!</a></p>
      <p>You stay on the waiting list until you book or leave it.</p>
      <p>#{h(studio)}</p>
      """)

    case Mailer.deliver(email) do
      {:ok, _} -> :ok
      {:error, e} -> {:error, e}
    end
  end

  defp h(s), do: s |> Phoenix.HTML.html_escape() |> Phoenix.HTML.safe_to_string()
end
