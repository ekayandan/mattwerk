# Waiting list for full classes

Implements issue #6. Read with [challenge.md](challenge.md) and [booking-before.md](booking-before.md).

## Goal

Evening classes were 96% booked but only 71% of mats were used: members cancel in the afternoon or don't come, and nobody takes the spot, while Lena gets WhatsApp messages asking if something opened. The waiting list lets those people ask in the app, and tells them the moment a mat frees up, so the spot is rebooked instead of staying empty. Target (not measured here): used mats as a share of booked mats for full classes goes up from 71%.

## User flows

**Member**
- Class page, class full, not booked: "Join waiting list" button. After joining: "You're on the waiting list" with a "Leave waiting list" button.
- A booking attempt that loses the race (`{:error, :full}`) shows "Sorry, this class just filled up" and the join button.
- When a mat frees up, everyone on the list gets an email with a link to the class page. The first to press Book gets the mat (via `Bookings.book/2`). Everyone else stays on the list and sees "Full" again.
- Booking the class removes the member from its list. Leaving is possible any time.
- My bookings: section "Waiting list" with the classes the member waits for and a "Leave" button.
- No position number is shown (see decision log).

**Owner**
- Attendees page: read-only "Waiting list" with names and when they joined, oldest first.

## Data model

`waitlist_entries`: `id`, `user_id`, `class_id` (both FK, `on_delete: :delete_all`), timestamps (`inserted_at` = order). Unique index on `(user_id, class_id)`. Booking counts and the `bookings` table are untouched.

## Modules

- `Studio.Waitlist` (context): `join/2`, `leave/2`, `on_list?/2`, `list/1`, `for_user/1`, `remove/2`, `spot_opened/1`.
- `Studio.Waitlist.Entry`: schema.
- `Studio.Notifier` (behaviour = channel): `spot_opened(user, class) :: :ok | {:error, term}`. `Studio.Notifier.Email` is the Swoosh implementation over `Studio.Mailer`. The waitlist never calls Swoosh. Channels are a configured list (`config :studio, :notifiers`), so SMS/push/WhatsApp/in-app are more modules in that list.
- `Studio.Waitlist.Strategy` (behaviour = audience): `recipients(class, entries) :: [entry]`. `Studio.Waitlist.Strategy.Everyone` returns all entries. Configured with `config :studio, :waitlist_strategy`.

Channel (how) and strategy (who) are independent: `Waitlist.spot_opened/1` asks the strategy for recipients, then hands each to the notifier(s).

## Notification flow

`Bookings.cancel/2` succeeds -> `Waitlist.spot_opened(class_id)`:
1. Skip if the class has started or has no free mat.
2. `strategy.recipients(class, entries_in_join_order)`.
3. Drop members currently blocked by late-cancel strikes (`Bookings.blocked_until/1`).
4. `Notifier.spot_opened/2` for each. Failures are logged and never break the cancel.

Emails go out even if the user has `no_mail` (that toggle is for reminders).

### How tiering plugs in later
A tiered strategy implements the same `recipients/2` (e.g. first X by `inserted_at`). To widen the circle over time it re-invokes `Waitlist.spot_opened/1` from a timer or job, tracking which round it is on. That needs a `notified_at` column on entries, deliberately not added now. Callers (`Bookings.cancel`) do not change.

## Rules and assumptions

- Join only while the class is full, open for booking, not started, and the member has no active booking for it.
- One entry per member and class (unique index).
- Blocked members may join; they are not emailed while blocked.
- Booking via `Bookings.book/2` deletes the member's entry. Cancelling later does not re-add them.
- No limit on list length. Entries are not purged; views ignore started classes.
- Taking a mat from the list carries no extra penalty or strike.

## Edge cases

- Several cancels: each one notifies the whole list again (no dedup).
- Everyone emailed, one mat: first booking wins; the others get `{:error, :full}`, stay on the list, and are offered the list. Concurrency safety belongs to `Bookings.book/2` (issue #5).
- Member books directly while on the list: entry removed.
- Class or user deleted: entries removed by FK cascade.
- Join while a spot is free: refused ("book instead").

## Out of scope

Tiered notification, `notified_at` tracking, positions, owner edits to the list, other channels, auto-booking from the list, special late-cancel rules for list spots, purging old entries.

## Decision log

Decisions
- **Separate table, bookings untouched.** Counts and strikes stay exactly as they were; the list can't corrupt capacity.
- **Notify everyone on the list (v1), first to book wins.** Agreed with the product owner; simplest thing that fills mats. The audience is a swappable `Waitlist.Strategy` so tiering needs no caller change.
- **Channel behind `Studio.Notifier`.** The waitlist never calls Swoosh. Email is the only implementation; others are added to `config :studio, :notifiers`. Kept separate from (and composable with) the strategy.
- **Email even with `no_mail`.** That toggle is labelled "Reminder emails"; the spot-opened email is something the member asked for by joining.
- **No position shown.** Everyone is notified at once, so a rank would mislead. `inserted_at` order is kept for the owner list and future tiering.
- **Always book through `Bookings.book/2`.** Only two small additions to `bookings.ex`: `Waitlist.remove` after the insert in `book`, `Waitlist.spot_opened` after a successful cancel, plus a public `blocked_until/1`. `book/2` itself is not restructured, so the issue-5 change (transaction, `FOR UPDATE`, partial unique index on active `(user_id, class_id)`) merges cleanly. Expect a trivial merge in the insert block.
- **Blocked members may join but are not emailed while blocked.**
- **No cut-off except class start; no limits; no purge; no extra strike for list spots.**
- **Owner list is read-only.**
- Failed notification never breaks a cancel (logged).

Assumptions (Lena can't answer)
- Members want to hear about any freed mat until class starts, including very late ones.
- 14-day booking window applies to joining too.
- Notifying the whole list can disappoint people who lose the race; accepted for v1.

Verified
- `mix format`, `mix compile --warnings-as-errors`, `mix test`: all pass (82 tests).
- Tests cover join/leave/order/uniqueness, removal on booking, email on cancel (incl. `no_mail`, blocked, started class, custom strategy), and the LiveViews (class page join/leave, losing the race, live update, My bookings, admin list).
- Not verified: the browser UI by hand, real mail delivery, concurrent booking (issue 5), and the actual effect on mat usage.
- Changed one existing test: the full-class flash text is now "Sorry, this class just filled up. You can join the waiting list."
- **Capacity increase also notifies** (added after review): when the owner raises a class's capacity in the class editor, `Waitlist.spot_opened/1` runs just like after a cancellation. Edits that don't raise capacity send nothing. Found by hand testing; covered by `class_editor_live_test.exs` "raising capacity emails the waiting list".
- **Pages never act on a stale state** (added after review): the class page reloads the class (capacity included), count, booking and waiting-list state on every `class_changed` broadcast and after every action, success or error. My bookings subscribes to the same broadcasts and reloads after errors. A member on the list can leave it even when a spot is free. Found by hand testing; covered by `test/studio_web/integration/stale_state_test.exs`.
