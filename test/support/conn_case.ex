defmodule StudioWeb.ConnCase do
  use ExUnit.CaseTemplate

  using do
    quote do
      @endpoint StudioWeb.Endpoint

      use StudioWeb, :verified_routes

      import Plug.Conn
      import Phoenix.ConnTest
      import StudioWeb.ConnCase
      import Studio.Fixtures
    end
  end

  def log_in(conn, user) do
    Plug.Test.init_test_session(conn, %{uid: user.id})
  end

  setup tags do
    Studio.DataCase.setup_sandbox(tags)
    {:ok, conn: Phoenix.ConnTest.build_conn()}
  end
end
