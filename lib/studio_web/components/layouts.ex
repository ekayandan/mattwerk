defmodule StudioWeb.Layouts do
  use StudioWeb, :html

  embed_templates "layouts/*"

  attr :flash, :map, required: true
  attr :current_user, :any, default: nil
  attr :tab, :string, default: nil
  attr :wide, :boolean, default: false

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header class="sticky top-0 z-40 border-b border-base-300 bg-base-100">
      <div class={[
        "mx-auto flex h-14 items-center justify-between gap-4 pl-4 pr-2 sm:px-6",
        if(@wide, do: "max-w-5xl", else: "max-w-2xl")
      ]}>
        <a
          href="/"
          class="flex items-center gap-2 text-[17px] font-semibold tracking-tight text-neutral"
        >
          <span class="size-2.5 rounded-full bg-accent"></span>{Application.get_env(:studio, :name)}
        </a>
        <%= if @current_user do %>
          <nav class="flex items-center gap-1 text-sm" aria-label="Main">
            <.link
              navigate={~p"/"}
              class={[
                "hidden h-11 items-center rounded-field px-3 sm:flex",
                if(@tab == "s", do: "bg-primary/10 font-semibold text-primary", else: "font-medium")
              ]}
            >
              Schedule
            </.link>
            <.link
              navigate={~p"/bookings"}
              class={[
                "hidden h-11 items-center rounded-field px-3 sm:flex",
                if(@tab == "b", do: "bg-primary/10 font-semibold text-primary", else: "font-medium")
              ]}
            >
              My bookings
            </.link>
            <%= if @current_user.role == "owner" do %>
              <.link
                navigate={~p"/admin/classes"}
                class={[
                  "hidden h-11 items-center rounded-field px-3 sm:flex",
                  if(@tab == "c", do: "bg-primary/10 font-semibold text-primary", else: "font-medium")
                ]}
              >
                Classes
              </.link>
            <% end %>
            <.link
              href={~p"/logout"}
              method="delete"
              class="flex h-11 min-w-11 items-center justify-center gap-2 rounded-field px-3 font-medium"
              aria-label="Log out"
            >
              <.icon name="hero-arrow-right-start-on-rectangle" class="size-5" />
              <span class="hidden sm:inline">Log out</span>
            </.link>
          </nav>
        <% end %>
      </div>
    </header>

    <main class={[
      "mx-auto space-y-4 px-4 pt-4 pb-24 sm:px-6 sm:pt-6 sm:pb-10",
      if(@wide, do: "max-w-5xl", else: "max-w-2xl")
    ]}>
      {render_slot(@inner_block)}
    </main>

    <%= if @current_user do %>
      <nav
        class={[
          "fixed inset-x-0 bottom-0 z-40 grid border-t border-base-300 bg-base-100 pb-[env(safe-area-inset-bottom)] sm:hidden",
          if(@current_user.role == "owner", do: "grid-cols-3", else: "grid-cols-2")
        ]}
        aria-label="Main"
        id="tabs"
      >
        <.link
          navigate={~p"/"}
          class={[
            "flex h-16 flex-col items-center justify-center gap-0.5 text-xs",
            if(@tab == "s",
              do: "font-semibold text-primary",
              else: "font-medium text-base-content/80"
            )
          ]}
        >
          <.icon name="hero-calendar-days" class="size-6" /> Schedule
        </.link>
        <.link
          navigate={~p"/bookings"}
          class={[
            "flex h-16 flex-col items-center justify-center gap-0.5 text-xs",
            if(@tab == "b",
              do: "font-semibold text-primary",
              else: "font-medium text-base-content/80"
            )
          ]}
        >
          <.icon name="hero-bookmark" class="size-6" /> My bookings
        </.link>
        <%= if @current_user.role == "owner" do %>
          <.link
            navigate={~p"/admin/classes"}
            class={[
              "flex h-16 flex-col items-center justify-center gap-0.5 text-xs",
              if(@tab == "c",
                do: "font-semibold text-primary",
                else: "font-medium text-base-content/80"
              )
            ]}
          >
            <.icon name="hero-list-bullet" class="size-6" /> Classes
          </.link>
        <% end %>
      </nav>
    <% end %>

    <.flash_group flash={@flash} />
    """
  end

  attr :flash, :map, required: true
  attr :id, :string, default: "flash-group"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 [[data-theme-source=system]_&]:!left-0 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
