# Decisions

Short log for the Mattwerk challenge ([docs/challenge.md](docs/challenge.md)). Full reasoning per area: [booking-before.md](docs/booking-before.md) → [booking-after.md](docs/booking-after.md), [overbooking.md](docs/overbooking.md), [waitlist.md](docs/waitlist.md). Work was split into issues #1–#6 on the fork, in this order.

## Time spent

About 4–5 hours of active work, spread over two days (about 7 hours of clock time with breaks), so over the ~4 hours asked for. Planning (reading the code, documenting the before state, agreeing the issue list) took under an hour of that. The extra time went into the fixes that had to come before the waiting list (#4, #5) and into making pages stay correct when they are out of date.

## Decisions and why

1. **Fix first, then build.** Reading the code showed bugs that the waiting list would make worse, so they came first: wrong schedule count after a cancel (#1), unclear "did I get in" (#2), booking logic duplicated across LiveViews (#3), anyone could cancel anyone's booking (#4), two members could book the last mat (#5). Then the waiting list (#6).
2. **#4 fixed although outside the brief.** Once #3 existed it was one `where` clause. With a waiting list it would let a member cancel someone's booking and take the freed mat.
3. **One booking module.** `Studio.Bookings.book/2` and `cancel/2` return `{:ok, _}` / `{:error, reason}`. Every caller gets the same rules, and each reason gets its own message instead of "Something went wrong".
4. **Overbooking: row lock, not a queue.** Booking locks the class row, re-checks and re-counts, then inserts. The loser is told "this class just filled up" and offered the waiting list. A partial unique index blocks double booking. Smallest correct change, no new dependency.
5. **Waiting list in its own table.** Booking counts and late-cancel strikes are untouched, so the list can't corrupt capacity.
6. **Notify everyone, first to book wins.** No auto-booking and no confirmation window: a late-afternoon spot must be filled fast, and auto-booking someone who has made other plans creates a no-show. Who is notified is a swappable strategy, so a tiered version (first X people, widening over time) needs no caller change. The strategy and the channel interface (7) cost about 10 lines each; they are there because Lena's WhatsApp messages make a second channel likely, not because they are needed today.
7. **Channel behind an interface.** `Studio.Notifier` with email as the only implementation; SMS, push or WhatsApp are new modules in config.
8. **No list position shown.** Everyone is notified at once, so a rank would promise something the system doesn't do.
9. **Capacity increases count as freed spots.** Raising capacity notifies the list, like a cancellation.
10. **Pages resync on every change and after every failed action.** A failure caused by a stale page shows the reason and the current state, never the old buttons.
11. **Waiting-list emails are sent in the background.** A cancel or capacity change returns at once; the emails go out in a supervised task. Like the reminder timers, a task in flight is lost on restart; acceptable for a first version.
12. **Bookings made from the waiting list are marked** (`from_waitlist`), and the owner's class page shows how many there were next to booked and checked-in. This is the start of measuring Lena's goal (more mats used), not a full report.
13. **No new dependencies.**

## Assumptions (Lena can't answer)

- The 71% → higher goal is about refilling cancelled spots; no-shows without a cancel are not addressed (no penalty added).
- Members want to hear about a free mat right up to class start.
- "Spot opened" emails go out even if the member turned off reminder emails; joining the list is the opt-in.
- Members blocked by late cancellations may join the list but get no emails while blocked.
- No list limit, no extra penalty for spots taken from the list, the owner's view of the list is read-only.
- Each new free mat emails the whole list again; acceptable for a first version.
- Email is enough for now, although members currently ask on WhatsApp and may not read an email in the afternoon. Another channel is a new `Studio.Notifier` module.

## Where you used AI, and what you checked yourself

**Where AI was used.** Claude Code (Opus) read the code base, wrote the before/after documentation and the issue texts, and did a first review of all agent work. I decided what was merged, after the checks below. Sonnet sub-agents implemented the issues: #1–#2 together, #3–#4 together, then #5 and #6 in parallel in separate git worktrees. Each agent wrote its design doc before coding, asked its open questions before starting (relayed to me and answered by me), and wrote tests. AI also wrote this file from the decision logs in `docs/`.

**How I guided it.**
- Set the scope from the brief and had it saved into `CLAUDE.md`, so every session and agent read it first.
- Asked for the "before" state of the booking area to be documented before changing anything, and an issue list to be drafted and agreed before any issue was opened.
- Decided the issue order (bug fix, status clarity, refactor, security, race, waiting list), and decided to fix the cancel-anyone hole although it is outside the brief.
- Answered the waiting-list design questions: a notification interface for future channels, notify everyone, no position number, the rest of the proposed defaults.
- Reviewed the UI: removed a double tick and the cancel animation, kept the confetti.

**What I checked myself: bugs found by hand testing.** Each one became an automated test.

| Bug I found | Fix | Test |
|---|---|---|
| Schedule list didn't update after a cancel (the class page did) | Count only active bookings in the week query | `schedule_test.exs` "does not count cancelled bookings", `schedule_live_test.exs` "updates live after a cancel" |
| Raising capacity didn't notify the waiting list | Class editor calls `Waitlist.spot_opened/1` when capacity goes up | `class_editor_live_test.exs` "raising capacity emails the waiting list" |
| On the list, owner raises capacity, member leaves without refreshing: count stays old | Class page reloads the class and its state on every broadcast and after every action; Leave shown when a spot is free | `stale_state_test.exs` "owner raises capacity: waiting member sees the free spot live, then leaves the list" |
| Full class, capacity raised, "Join waiting list" → "there is already a free spot", but the page can't book without a refresh | Same; failed actions resync the page | `stale_state_test.exs` "join on a page that missed a capacity change" |
| I asked for every other failure caused by a stale page to be checked the same way | Same | `stale_state_test.exs`: book on a page that missed the class filling up; cancel a booking already cancelled elsewhere; class deleted while open; My bookings cancel and live update |

**What I checked myself: manual scenarios turned into automated tests.**

| Manual scenario | Test |
|---|---|
| Join the waiting list → lower capacity by one → raise by one (no email, still full) → raise again (email) → raise again (email again) | `test/studio_web/integration/waitlist_capacity_test.exs` |
| The stale-page cases above, across a member and an owner session | `test/studio_web/integration/stale_state_test.exs` |

**Also checked.**
- Every agent result was re-run before merging: `mix format`, `mix compile --warnings-as-errors`, `mix test` (108 passing at the end; coverage in `docs/coverage.md`).
- New tests fail on the old code: the capacity scenario without its fix, 7 of 8 stale-page tests on the old LiveViews, and the race tests without the row lock.
- A fresh `mix setup` still works with the new unique index. The seed data contained duplicate active bookings; they are now deduped, and this was proved on a throwaway database.
- The booking, cancel, booked-state, waiting-list and email flows were clicked through in the browser.

## Not done

- The effect on mat usage is not measured yet: the owner sees per class how many bookings came from the list, but there is no monthly booked-vs-used report like the one Lena made by hand.
- No-shows without a cancel are not addressed. A next step: let the owner release unclaimed mats a few minutes after class start, or count no-shows like late cancels.
