# Overbooking: two members can book the last mat (issue #5)

## Problem

`Studio.Bookings.book/2` reads the active-booking count, compares it with `classes.capacity`, then inserts. These are separate statements with no transaction and no lock. The database does not enforce capacity or uniqueness either.

The race, capacity 1, zero bookings so far:

1. Member A: `count = 0` (passes `0 < 1`).
2. Member B: `count = 0` (passes `0 < 1`).
3. A inserts a booking. B inserts a booking.
4. The class now has 2 active bookings for 1 mat.

The same window lets one member book the same class twice (two tabs, double click, retry); today only the UI prevents it by hiding the Book button. Seed data already contains 10 `(user, class)` pairs with more than one booking, so this has happened.

It must be fixed before the waiting list (issue #6): promoting someone from the list fills a freed mat at the same moment members may book it directly, which would be the same race, automated.

## Options considered

| Option | Verdict |
|---|---|
| Lock the class row (`SELECT ... FOR UPDATE`) inside a transaction, re-count, insert | **Chosen.** Simple, serialises bookings per class only, works with the existing schema, readable. |
| `SERIALIZABLE` transaction + retry on serialization failure | Correct, but needs retry logic and fails more often than it has to; harder to reason about. |
| Advisory lock (`pg_advisory_xact_lock(class_id)`) | Equivalent to the row lock, but invisible in the schema and not tied to the row; no benefit here. |
| Counter column on `classes` with a `CHECK (booked <= capacity)` | Strongest guarantee, but a denormalised counter must be kept in sync on every cancel/promote/admin edit; larger change than the issue asks for. |
| Serialise in a GenServer | Only correct on a single node; the DB is the right place. |
| Unique index for duplicates (together with the lock) | **Chosen** for the same-user case: the lock does not need to know about it, the DB guarantees it even for code paths that bypass `book/2`. |

## Chosen design

### Capacity: row lock

`Bookings.book/2` runs inside `Repo.transaction/1`:

1. `SELECT ... FROM classes WHERE id = $1 FOR UPDATE` (`lock: "FOR UPDATE"`). This also gives a fresh copy of the class, so an admin edit of capacity or start time is respected.
2. Re-run the checks inside the lock: strike block, started, booking window open, capacity (`count < capacity`).
3. Insert the booking.

Concurrent bookers of the same class queue on the row lock; whoever gets it second sees the first one's committed booking in its count and gets `{:error, :full}`. Different classes do not block each other. The lock is held only for a few small statements.

Side effects stay **outside** the transaction and run only after commit: reminder timer (`ReminderScheduler.add/2`) and the PubSub broadcast (`Schedule.pub/1`). Otherwise a rolled-back booking could leave a reminder or announce a spot that was never taken, and subscribers could re-read before the commit is visible.

`cancel/2` is not changed: cancelling only lowers the count, so it cannot violate capacity. (Issue #6 must take the same class lock when it promotes.)

### Duplicates: partial unique index

Migration adds `CREATE UNIQUE INDEX bookings_user_class_active_index ON bookings (user_id, class_id) WHERE cancelled = false`. A cancelled booking does not block re-booking the class later (cancelled rows are kept as history).

`book/2` first checks for an existing active booking inside the lock (clean `{:error, :already_booked}` without relying on an exception), and the insert also uses a changeset `unique_constraint` so that if the index ever fires it maps to the same `{:error, :already_booked}`. The lock makes the pre-check race free for the same class; the index is the backstop.

The seed data contains active duplicates, so the index could not be created. The migration first soft-cancels the extras: per `(user_id, class_id)` it keeps one active booking (the checked-in one if any, otherwise the oldest) and sets the others to `cancelled = true` with `cancelled_at = NULL`. `NULL` is deliberate: strikes (late-cancel block) are only counted for cancellations with a `cancelled_at`, so cleaning data does not penalise members. Nothing is deleted. The migration is not reversible for the data part (the index drop is).

### Messages

| Reason | Text |
|---|---|
| `:full` | "Sorry, this class just filled up." |
| `:already_booked` | "You already have a spot in this class." |

(`:full` is also what a member sees when they click Book on a stale page; "just filled up" is accurate in both cases.)

## Assumptions

- A member has at most one active booking per class; a cancelled one may be replaced by a new booking.
- Capacity is enforced by the application under a row lock, not by a DB constraint; direct SQL inserts or code that skips `book/2` are not protected (only the per-user duplicate is).
- Single PostgreSQL primary; row locks are enough, no cross-database coordination.
- When duplicates exist, one active booking per pair is the intended state; the kept row is the one most likely to matter (checked in, else oldest). Existing capacity overruns from old duplicates or past races are not repaired.

## Tests

- `test/studio/bookings_concurrency_test.exs` (`async: false`): 30 members race for the last of 5 mats (exactly one wins, 29 get `{:error, :full}`); 40 members for 4 mats (exactly 4 win); one member firing 15 parallel requests (exactly one booking, the rest `:already_booked`); a losing request sends no broadcast and no reminder. Active bookings are counted from the DB after every race.
- `test/studio/bookings_test.exs`: `:already_booked`, re-booking after cancelling, and the DB unique index rejecting a raw duplicate insert (cancelled duplicates allowed).
- `test/studio_web/live/booking_live_test.exs`: "just filled up" and "already have a spot" messages.
- Existing tests keep passing.

Sandbox note: in the Ecto sandbox's shared mode all processes use one DB connection, so parallel tasks are serialised by the connection itself and a missing `FOR UPDATE` would go unnoticed. The concurrency tests therefore switch the sandbox to `:auto`: rows are really committed, each task gets its own connection, and the tests delete everything in `on_exit` and restore `:manual`. They need `async: false` for that reason (global mode switch, shared tables).

## Decision log

Decisions
- Row lock on `classes` (`FOR UPDATE`) in a transaction, re-check and re-count inside it: smallest change that makes the existing check-then-insert correct, per-class only, no new schema or dependency.
- Partial unique index on `(user_id, class_id) WHERE cancelled = false` plus an in-lock pre-check: clean `:already_booked` result, DB as backstop; cancelled rows stay as history and can be re-booked.
- Reminder timer and PubSub broadcast only after commit: no phantom reminders or broadcasts for rolled-back bookings.
- Migration cleans seed duplicates by soft-cancelling extras with `cancelled_at = NULL`: no data lost, and no late-cancel strikes created by a data fix.
- `priv/repo/seeds.exs` applies the same dedupe rule to the CSV rows before insert (keep checked-in, else oldest; extras soft-cancelled, `cancelled_at` nil), because migrations run before seeds on a fresh `mix setup`/`mix ecto.reset` and the CSV has duplicate active pairs. The migration cleanup stays for existing databases.
- `cancel/2` left unchanged (it can only lower the count). Issue #6 promotion must take the same class lock.
- Messages: "Sorry, this class just filled up." for `:full`; "You already have a spot in this class." for `:already_booked`.

Assumptions
- One active booking per member per class; capacity enforced by the app under the lock, not by a DB constraint; single PostgreSQL primary; old overruns are not repaired.

Verified myself
- `mix format`, `mix compile --warnings-as-errors`, `mix test` all green; the new test files were run several times in a row without flakiness.
- Removing `lock: "FOR UPDATE"` makes the two capacity race tests fail (the single-member race still passes because the unique index catches it), so the tests really exercise the lock.
- Migration ran against a scratch DB seeded with `priv/repo/seeds.exs` (which has duplicate active pairs): the index was created, `rollback` and re-`migrate` work.
- Fresh setup: migrate + `seeds.exs` from scratch on a scratch DB (`studio_testseedcheck`, dropped afterwards) succeeds with the index in place; 0 duplicate active pairs remain.
- Not verified: behaviour under multiple app nodes against a real production-size database; LiveView in a browser.
