# Booking, cancellation and waiting list — state after

Counterpart to [booking-before.md](booking-before.md): same area, after issues #1–#6. Details of the two larger changes are in [overbooking.md](overbooking.md) and [waitlist.md](waitlist.md).

## Data model

```
users 1───* bookings *───1 classes
users 1───* waitlist_entries *───1 classes      (new)
```

- `bookings` unchanged in shape. New **partial unique index** on `(user_id, class_id) WHERE cancelled = false`: one active booking per member per class. Cancelled rows stay as history.
- `waitlist_entries` (new): `user_id`, `class_id`, timestamps; unique `(user_id, class_id)`; `inserted_at` is join order. Booking counts never look at this table.
- Capacity is enforced under a row lock (below), not by a DB constraint.

## Modules

| Before | After |
|---|---|
| Book logic inside `BookingLive`; cancel copied in `BookingLive` and `MyBookingsLive` | `Studio.Bookings`: `book/2`, `cancel/2`, `count/1`, `mine/2`, `blocked_until/1`. LiveViews only call it and render the result. |
| — | `Studio.Waitlist`: `join/2`, `leave/2`, `on_list?/2`, `list/1`, `for_user/1`, `remove/2`, `spot_opened/1` |
| — | `Studio.Notifier` behaviour (channel) + `Studio.Notifier.Email`; `Studio.Waitlist.Strategy` behaviour (audience) + `Strategy.Everyone` |

## Flows

### Book — `Bookings.book(user, class_id)`
1. Transaction: lock the class row (`SELECT … FOR UPDATE`).
2. Checks in order: blocked by late cancels → started → not open yet → already booked → full.
3. Insert; the unique index is the backstop for `:already_booked`.
4. After commit only: reminder timer, remove the member from the class's waiting list, broadcast `{:class_changed, id}`.
5. Returns `{:ok, booking}` or `{:error, reason}`; each reason has its own message on the class page (no more blanket "Something went wrong").

### Cancel — `Bookings.cancel(user, booking_id)`
Only the member's **own active** booking; anything else → `{:error, :not_found}`, nothing changes. On success: soft-cancel, delete the reminder, broadcast, then `Waitlist.spot_opened/1`.

### Spot opened — `Waitlist.spot_opened(class_id)`
Triggered by a cancel **and** by the owner raising capacity. Skips started classes and classes with no free mat. Strategy picks recipients (v1: everyone on the list), members blocked by late cancels are dropped, each gets a notification through the configured channels (v1: email, even with `no_mail`). First to book wins; the others stay on the list.

### Live state
- `ScheduleLive`: counts only active bookings; "Booked" badge on the member's own classes.
- `BookingLive`: reloads the class (capacity included), count, booking and list state on every broadcast **and after every action, success or error**. A deleted class sends the member back to the schedule.
- `MyBookingsLive`: now subscribes to broadcasts; reloads after errors. Shows a "Waiting list" section.
- `Admin.AttendeesLive`: read-only waiting list.

## Member-visible states on the class page

| State | Shown |
|---|---|
| Booked | "Class booked" panel with day/time, Cancel booking button; confetti once after booking |
| Free spot | Book button (plus "Leave waiting list" if on the list, with a note that a spot is open) |
| Full, not on list | "Join waiting list" |
| Full, on list | "You're on the waiting list", Leave button |
| Failure | Specific reason: filled up, already booked, not open yet (date), started, blocked (until date), not your booking |

## Problems from booking-before.md

| # | Problem | Status |
|---|---|---|
| 1 | Schedule counted cancelled bookings | Fixed (#1) |
| 2 | "Did I get in?" unclear, generic errors | Fixed (#2) |
| 3 | Anyone could cancel anyone's booking | Fixed (#4) |
| 4 | Two members could book the last mat; double booking | Fixed (#5) |
| 5 | Reminder timers in memory, lost on restart | **Open** — spot-opened emails are sent immediately, so not affected |
| 6 | Booking logic in LiveViews, duplicated | Fixed (#3) |

## Tests

`mix test`: **101 tests, all passing** (36 at the start). New or extended:

| File | Covers |
|---|---|
| `test/studio/bookings_test.exs` | every book reason, cancel own/other/unknown, reminders, broadcasts |
| `test/studio/bookings_concurrency_test.exs` | parallel bookings of the last spot never exceed capacity; fails without the lock |
| `test/studio/waitlist_test.exs` | join/leave/order/uniqueness, removal on booking, email on cancel (`no_mail`, blocked, started, custom strategy) |
| `test/studio_web/live/waitlist_live_test.exs` | class page join/leave, losing the race, My bookings, admin list |
| `test/studio_web/integration/waitlist_capacity_test.exs` | manual capacity scenario (lower, raise to full, raise twice → two emails) |
| `test/studio_web/integration/stale_state_test.exs` | 8 stale-page scenarios: missed updates and failed actions resync the page |
| existing schedule / booking / my-bookings / class-editor tests | extended for #1, #2, #4 and capacity notification |

Still not covered: JavaScript (confetti), real mail delivery, multiple app nodes.
