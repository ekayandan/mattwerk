defmodule Studio.Notifier.EmailTest do
  use Studio.DataCase

  import Swoosh.TestAssertions

  test "spot_opened email links to the class" do
    u = user()
    c = class()
    assert :ok = Studio.Notifier.Email.spot_opened(u, c)

    assert_email_sent(fn e ->
      url = StudioWeb.Endpoint.url() <> "/classes/#{c.id}"
      assert e.html_body =~ ~s(<a href="#{url}">Book it now!</a>)
      assert e.html_body =~ "Hurry up"
      assert e.text_body =~ url
    end)
  end
end
