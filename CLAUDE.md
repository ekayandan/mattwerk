# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Scope: the challenge brief

This repo is being worked on as a take-home challenge. **Read [docs/challenge.md](docs/challenge.md) before planning any work** — it defines the scope (original PDF: `docs/challenge.pdf`). In short:

- Build what Lena (studio owner) asked for: a **waiting list** so cancelled spots in (mostly evening) classes go to people who want them, raising actual mat usage (96% booked vs 71% used). Late cancels and no-shows are the cause.
- Also address: members are **never sure if they "got in"** (booking-status clarity).
- Lena can't answer questions: where her message is open, decide and record the assumption.
- Budget ~4 hours; if unfinished, say what's missing. Any new dependency needs a justification.
- Deliverables: a PR from a branch into the fork's `main` with a description, and a short **`DECISIONS.md`** (decisions + why, where AI was used, what was checked by hand).

## What this is

Mattwerk is the class-booking app for Studio Linde (Phoenix LiveView, Elixir 1.18 / OTP 27, PostgreSQL). Members book classes; the owner (role `"owner"`) edits the timetable and checks people in. The OTP app and module namespace is `Studio` / `StudioWeb`.

## Commands

```bash
docker compose up -d          # PostgreSQL, if none is running (login postgres/postgres; override with PGUSER/PGPASSWORD/PGHOST/PGPORT)
mix setup                     # deps, create/migrate/seed DB, assets
mix phx.server                # http://localhost:4444
mix ecto.reset                # drop + reseed (seed dates are relative to today)
mix test                      # creates/migrates the test DB first
mix test test/studio/schedule_test.exs:42   # single file / single test
mix format
```

Seeded logins all use password `namaste` (owner: `lena@studiolinde.example`; members in `priv/repo/seed/users.csv`). Dev mail is not sent; view it at `/dev/mailbox`.

## Architecture

- **Contexts (`lib/studio/`)**: `Studio.Schedule` (classes: week building/grouping, capacity via `left/1`/`full/1`, CRUD, PubSub), `Studio.Booking` (schema + `q/1` active-bookings query and `n/1` count), `Studio.User`, `Studio.Utils` (time-zone conversion and formatting helpers). Function names are terse abbreviations (`ins`, `upd`, `wk`, `grp`, `f(dt, :t)` …) — read the definitions before assuming behavior.
- **Bookings are soft-cancelled**: `cancelled` boolean plus `cancelled_at`; queries for active bookings must filter `cancelled == false` (use `Booking.q/1`). Check-in is `checked_in_at`.
- **Time**: stored in UTC; displayed in `Utils.tz()` (config `:tz`, default `Europe/Berlin`) via `Utils.loc/f`. Class end = `starts_at + duration` (default 75 min).
- **Real-time updates**: changes broadcast `{:class_changed, id}` on PubSub topic `"schedule"` (`Schedule.pub/1`, `Schedule.sub/0`); LiveViews subscribe to refresh counts.
- **Reminders**: `Studio.ReminderScheduler` is an in-memory GenServer (started in the supervision tree) holding `Process.send_after` timers keyed by booking id, firing 24h before class. `add/2` on booking, `del/1` on cancel. Timers are not persisted — lost on restart. It skips cancelled bookings and users with `no_mail`.
- **Auth (`StudioWeb.Auth`)**: session key `:uid`; plugs `fetch_user`/`need_user`/`need_owner` and `on_mount` hooks `:user`/`:owner`. Passwords hashed with Pbkdf2.
- **Routes**: member LiveViews `/` (ScheduleLive), `/classes/:id` (BookingLive), `/bookings` (MyBookingsLive); owner LiveViews under `/admin` (`ClassEditorLive`, `AttendeesLive`). Login is a plain controller (`SessionController`).
- **Tests**: `test/support/fixtures.ex` (`Studio.Fixtures.user/owner/class` insert directly via Repo; fixture password is `"secret"`), plus `ConnCase`/`DataCase`.
