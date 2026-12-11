# Issues

Draft of the issues to open on the fork, from the findings in [booking-before.md](booking-before.md). Order below is the proposed work order. Opened on the fork as ekayandan/mattwerk#1–#6, in the same order.

---

## 1. Schedule shows wrong "spots left" after a cancellation

**Type:** bug · **Size:** S

`Schedule.wk/2` (`lib/studio/schedule.ex`) left-joins all bookings, so cancelled bookings still count. After a cancel the schedule list reloads (PubSub works) but shows the old number. The class page is correct because it uses `Booking.n/1`.

**Fix:** only join active bookings (`b.cancelled == false` in the join condition, so classes with zero active bookings still appear).

**Done when:**
- Schedule shows the right count after a cancel, live.
- Tests: `Schedule.wk/2` ignores cancelled bookings; `ScheduleLive` updates after a cancel.

---

## 2. Members can't tell whether they got in

**Type:** UX · **Size:** S–M · **From Lena's message:** "never sure if they got in"

**Class page** (`BookingLive`): when booked, it shows a green "Book" button that does nothing plus a small "Cancel booking" link.
- Show a clear booked state, e.g. "Class booked ✓" with the date/time, and a proper cancel button.
- Confirm with a confetti after booking and trash or sad face animation after cancelling.
- Replace the generic "Something went wrong" with the real reason: class full, booking not open yet, class started, booking blocked after late cancellations (with the date it ends).

**Schedule list** (`ScheduleLive`): no sign of which classes you booked.
- Mark booked classes (e.g. "Booked" badge instead of spots-left).

**Done when:** each state has its own text and a test asserting it.

---

## 3. Move booking and cancelling into one module

**Type:** refactor · **Size:** S–M

Booking logic lives in `BookingLive`; cancel is copied in `BookingLive` and `MyBookingsLive`. Move both into a context (e.g. `Studio.Bookings.book/2`, `cancel/2`) that returns `{:ok, booking}` or `{:error, reason}`. LiveViews only call it and render the result.

Why here: issue 2 needs the error reasons, and issues 4–6 all change book/cancel. Doing it once avoids changing the same logic in two places.

**Done when:** no Repo booking writes left in LiveViews; existing tests pass unchanged.

---

## 4. Members can cancel other members' bookings

**Type:** security · **Size:** XS (after 3) · **Not in the brief**

Both cancel handlers take the booking `id` from the browser and never check the owner. Any logged-in member can cancel any booking by sending another id.

**Fix:** `cancel/2` takes the current user and only cancels their own booking; otherwise `{:error, :not_found}`.

Why not leave it: with a waiting list, cancelling someone's booking would hand their mat to the next person on the list — possibly the attacker. Once issue 3 is done the fix is one `where` clause and a test.

---

## 5. Two members can book the last mat

**Type:** bug · **Size:** M

Book counts active bookings, then inserts, with no transaction or lock. Two requests at the same time can both pass the count. Same user booking twice is also only blocked in the UI.

**Minimum fix:** book inside a transaction that locks the class row (`SELECT … FOR UPDATE`), re-counts, then inserts. The loser gets `{:error, :full}` → "Sorry, this class just filled up" (and, after issue 6, an offer to join the waiting list). Add a unique index on active `(user_id, class_id)`.

Why before the waiting list: promotion from the list fills a freed mat at the same moment members may be booking it directly. Without the lock that's the same race, now automated.

**Done when:** concurrent-booking test cannot exceed capacity.

---

## 6. Waiting list for full classes

**Type:** feature · **Size:** L · **Main request in the brief**

Detailed design to be agreed separately; open questions:
- Promotion: first version sends notification to anyone in the list. with a modular design to allow tiered notification (first notify X people in the list, and expand the circle in time) 
- Data: new `waitlist_entries` table (`user_id`, `class_id`, `inserted_at` for order, unique pair) — keeps booking counts untouched.
- Show position on the class page and in My bookings; owner sees the list on the attendees page.
