# Test coverage

Measured with Elixir's built-in `mix test --cover` (no extra dependency), 108 tests, all passing (figures below are from the 105-test run).
The run prints "threshold not met (90%)": that is Mix's default target, not a failing test.

**Whole app: 80.5% of lines.** The low files are code this work did not touch: shared UI
components (36%), the login page (0–55%), the router and app startup.

## Booking, cancel and waiting list

| Module | Coverage |
|---|---|
| `Studio.Bookings` (book / cancel) | 98.0% |
| `Studio.Waitlist` | 100% |
| `Studio.Waitlist.Entry`, `Strategy`, `Strategy.Everyone` | 100% |
| `Studio.Notifier` | 100% |
| `Studio.Notifier.Email` | 94.7% |
| `Studio.Booking` | 100% |
| `Studio.Schedule` | 89.1% |
| `StudioWeb.BookingLive` (class page) | 93.1% |
| `StudioWeb.MyBookingsLive` | 96.4% |
| `StudioWeb.ScheduleLive` | 86.3% |
| `StudioWeb.Admin.AttendeesLive` | 95.6% |
| `StudioWeb.Admin.ClassEditorLive` | 78.8% |

## Gaps closed after the first measurement

- A waiting-list email that fails is logged and everyone else is still emailed; a notifier
  that crashes never breaks the cancel (`test/studio/waitlist_test.exs`).
- Joining the waiting list for a class you already booked says so
  (`test/studio_web/live/waitlist_live_test.exs`).
- The reminder-email toggle on My bookings flips `no_mail` (`test/studio_web/live/my_bookings_live_test.exs`).

## Left uncovered, on purpose

- `Bookings` line 69: the unique-index fallback for a double booking. The check before it
  catches every normal case; this line only runs if two requests of the same member race,
  and the database index is the guard.
- Catch-all `handle_event`/`handle_info` clauses and fallback error texts.
- Existing code outside the brief: the class editor's week navigation, "new" and "change"
  paths and invalid-date message; daylight-saving edge cases in schedule dates; the
  past-classes list on the schedule page.
