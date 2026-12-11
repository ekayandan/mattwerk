# Booking & cancellation — state before the waiting list

Snapshot of how booking and cancelling work at commit `a6bd4f4` (initial import), before any change for the challenge in [challenge.md](challenge.md). Only the booking / cancel / capacity area is covered. A matching `booking-after.md` will describe the state after the waiting list.

## Data model

```
users 1───* bookings *───1 classes
```

- `bookings` is already the many-to-many join between `users` and `classes`. Columns: `user_id`, `class_id`, `cancelled` (bool, default false), `cancelled_at`, `checked_in_at`, timestamps.
- A cancelled booking is **kept** and flagged (`cancelled = true`); it is never deleted. "Active booking" therefore means `cancelled == false`.
- `classes.capacity` (1–60) is the number of mats. The schema has a virtual `booked` field, filled only by `Schedule.wk/2`.
- No DB constraints guard capacity or duplicates: no unique index on `(user_id, class_id)`, no check that active bookings ≤ capacity.

## Rules (config in `config/config.exs`)

| Rule | Where | Value |
|---|---|---|
| Booking window opens | `Utils.st/1`, `BookingLive` (hard-coded 14) | 14 days before start (`:days_ahead`) |
| Booking closes | `BookingLive` | at class start |
| Reminder email | `ReminderScheduler` | 24 h before start, only if booked > 24 h ahead and user has not set `no_mail` |
| Late cancel | `BookingLive` "book" | cancelled < `:late_hours` (3 h) before start |
| Booking block | `BookingLive` "book" | ≥ `:strikes` (3) late cancels in the last `:strike_days` (28) → no booking for `:block_days` (7) after the latest one |

No-shows (booked, never checked in) are shown as "Missed" in My bookings but count toward nothing.

## Flows

### Book — `StudioWeb.BookingLive.handle_event("book")`
1. Reload the class; count active bookings.
2. Check the strike block, that the class is in the future and within 14 days, and that count < capacity.
3. Insert a booking, schedule a reminder if the class is > 24 h away, broadcast `{:class_changed, class_id}` on PubSub `"schedule"`.
4. Any failed check → flash **"Something went wrong"** (same text for full, blocked, too early, started, or a crash).

### Cancel — two separate copies of the same logic
- `BookingLive.handle_event("cancel")` (class page, "Cancel booking" link)
- `MyBookingsLive.handle_event("cancel")` (My bookings, "Cancel" button)

Both: set `cancelled: true, cancelled_at: now`, delete the reminder timer, broadcast `{:class_changed, class_id}`. Nothing else happens with the freed mat: it just shows as free again.

### Live updates
Every LiveView that shows counts subscribes to `"schedule"`:
- `ScheduleLive` reloads the whole week via `Schedule.wk/2`.
- `BookingLive` recounts with `Booking.n/1` (active only).
- `Admin.AttendeesLive` reloads its attendee list.

## Known problems found while reading

1. **Schedule list stays stale after a cancel (reported bug).** `Schedule.wk/2` left-joins `bookings` and counts *every* booking, including cancelled ones. The PubSub broadcast does arrive and the list does reload, but the reload counts the cancelled booking again, so "N spots left" never goes up. The class page is correct because it uses `Booking.n/1`, which filters `cancelled == false`. The existing test `schedule_test.exs` "counts the bookings of each class" only uses active bookings, so it does not catch this.
2. **"Did I get in?" is unclear.** When the member has a booking, the class page shows a green **"Book"** button (no click handler) plus a small "Cancel booking" link. Nothing says "You're booked". Failures all say "Something went wrong", so a blocked or late member can't tell why.
3. **Anyone can cancel anyone's booking.** Both cancel handlers load the booking by the `id` sent from the browser and never check `booking.user_id == current_user.id`.
4. **Overbooking race.** Count-then-insert runs without a transaction or lock; two members booking the last mat at the same moment can both get it. Double booking of the same class by one user is also only prevented in the UI.
5. **Reminder timers live in memory** (`ReminderScheduler` GenServer state). A restart or deploy drops every pending reminder; they are not rebuilt on boot.
6. Booking and cancel logic sits in LiveViews, not in a context module, and is duplicated between `BookingLive` and `MyBookingsLive`.

## Tests and checks today

- `mix test`: **36 tests, all passing** (Elixir 1.20.5 / OTP 29 locally). Runs against a real PostgreSQL in the Ecto sandbox.
- `mix precommit`: compile with warnings as errors, `deps.unlock --unused`, `mix format`, `mix test`.
- No CI (no `.github/`), no Credo, no Dialyzer.

Booking-related coverage:

| File | Covers |
|---|---|
| `test/studio/schedule_test.exs` | week query, grouping, `left/full`, count of active bookings (not cancelled), CRUD, PubSub |
| `test/studio_web/live/booking_live_test.exs` | show, book, can't overbook (sequential only), late-cancel block, can't book a started class, cancel on class page |
| `test/studio_web/live/my_bookings_live_test.exs` | list, cancel, past bookings |
| `test/studio_web/live/schedule_live_test.exs` | week view, spots left / full, live update after a **booking** (not after a cancel) |
| `test/studio/reminder_scheduler_test.exs` | add/del timers, `no_mail`, no timer for tomorrow's class |
| `test/studio_web/live/admin/attendees_live_test.exs` | check-in |

Not covered: cancel → schedule count, cancelling someone else's booking, concurrent booking of the last spot, the "you're booked" state.
