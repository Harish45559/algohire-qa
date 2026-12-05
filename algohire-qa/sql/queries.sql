-- =====================================================================
-- Part 5: SQL data verification (PostgreSQL 16)
-- Run sql/schema_and_data.sql first. "Now" = 2026-03-01 00:00.
-- Convention used throughout: a booking occupies the nights from checkin
-- up to (not including) checkout, so the room is free again on the
-- checkout day. Status is compared case-insensitively because the data
-- holds both 'confirmed' and 'Confirmed' (see audit A12).
-- =====================================================================


-- =====================================================================
-- 1. REQUIRED QUERIES
-- =====================================================================

-- Q1. Every room with its number of confirmed bookings and their total value; LEFT JOIN with the status filter in ON keeps rooms with none at 0.
SELECT r.id,
       r.room_number,
       r.room_type,
       COUNT(b.id)                    AS confirmed_bookings,
       COALESCE(SUM(b.totalprice), 0) AS total_booked_value
FROM rooms r
LEFT JOIN bookings b
       ON b.room_id = r.id
      AND LOWER(b.status) = 'confirmed'
GROUP BY r.id, r.room_number, r.room_type
ORDER BY r.id;


-- Q2. Guests with more than one booking (any status), grouped by guest_id and filtered with HAVING.
SELECT g.id, g.firstname, g.lastname, g.email,
       COUNT(b.id) AS bookings
FROM guests g
JOIN bookings b ON b.guest_id = g.id
GROUP BY g.id, g.firstname, g.lastname, g.email
HAVING COUNT(b.id) > 1
ORDER BY bookings DESC, g.id;

-- Q2b. Same question per real person (email lower-cased): shows the duplicate Rahul Verma records (guests 1 and 4) together hold 3 bookings.
SELECT LOWER(g.email)        AS person_email,
       STRING_AGG(DISTINCT g.id::TEXT, ',') AS guest_ids,
       COUNT(b.id)           AS bookings
FROM guests g
JOIN bookings b ON b.guest_id = g.id
GROUP BY LOWER(g.email)
HAVING COUNT(b.id) > 1
ORDER BY bookings DESC;


-- Q3. Rooms free for the nights of 12 and 13 March (checkin 2026-03-12, checkout morning 2026-03-14): no non-cancelled booking overlaps [checkin, checkout).
SELECT r.id, r.room_number, r.room_type, r.beds, r.price_per_night
FROM rooms r
WHERE NOT EXISTS (
    SELECT 1
    FROM bookings b
    WHERE b.room_id = r.id
      AND LOWER(b.status) <> 'cancelled'
      AND b.checkin  < DATE '2026-03-14'   -- starts before we leave
      AND b.checkout > DATE '2026-03-12'   -- ends after we arrive
)
ORDER BY r.id;


-- Q4. Nights booked per room in March 2026, clipping stays that cross the month edges; cancelled and reversed-date bookings are excluded, rooms with none show 0.
SELECT r.id, r.room_number,
       -- CASE is needed: LEAST/GREATEST ignore NULLs in Postgres, so an unmatched row would otherwise count 31 nights
       COALESCE(SUM(CASE WHEN b.id IS NOT NULL THEN
           LEAST(b.checkout, DATE '2026-04-01')
         - GREATEST(b.checkin, DATE '2026-03-01')
       END), 0) AS nights_in_march
FROM rooms r
LEFT JOIN bookings b
       ON b.room_id = r.id
      AND LOWER(b.status) <> 'cancelled'
      AND b.checkout > b.checkin
      AND b.checkin  < DATE '2026-04-01'
      AND b.checkout > DATE '2026-03-01'
GROUP BY r.id, r.room_number
ORDER BY r.id;


-- =====================================================================
-- 2. DATA AUDIT
-- Each block: the problem, a likely application bug, and the constraint
-- that would have prevented it. Outputs are in sql/audit_outputs.txt.
-- =====================================================================

-- A1. Room number used by more than one room (101 = rooms 1 and 6).
--     App bug: room create/edit does not check for an existing number.
--     Prevent: UNIQUE (room_number).
SELECT room_number, COUNT(*) AS rooms, STRING_AGG(id::TEXT, ',') AS room_ids
FROM rooms GROUP BY room_number HAVING COUNT(*) > 1;

-- A2. Rooms with a missing or zero nightly price (rooms 5 and 7) - bookable for free or with no price at all.
--     App bug: price field optional / not validated as > 0 in admin room form.
--     Prevent: price_per_night INT NOT NULL CHECK (price_per_night > 0).
SELECT id, room_number, room_type, price_per_night
FROM rooms WHERE price_per_night IS NULL OR price_per_night <= 0;

-- A3. Duplicate guests: same person stored twice, emails differ only by case (guests 1 and 4).
--     App bug: guest lookup compares email case-sensitively, so a returning guest becomes a new record.
--     Prevent: UNIQUE index on LOWER(email) (or CITEXT column).
SELECT LOWER(email) AS email, STRING_AGG(id::TEXT, ',') AS guest_ids, COUNT(*)
FROM guests GROUP BY LOWER(email) HAVING COUNT(*) > 1;

-- A4. Same phone number on more than one guest.
--     App bug: no de-duplication on phone at sign-up / booking.
--     Prevent: UNIQUE (phone) if the business treats phone as identity.
SELECT phone, STRING_AGG(id::TEXT, ',') AS guest_ids
FROM guests WHERE phone IS NOT NULL GROUP BY phone HAVING COUNT(*) > 1;

-- A5. Invalid email format (guest 5 has no '@').
--     App bug: email validated only on the client, or not at all on the server.
--     Prevent: CHECK (email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$').
SELECT id, firstname, lastname, email
FROM guests WHERE email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$';

-- A6. Missing contact phone (guest 3) - owner cannot reach the guest.
--     App bug: phone optional in the booking form though the business needs it.
--     Prevent: phone TEXT NOT NULL (plus a format CHECK).
SELECT id, firstname, lastname, phone FROM guests WHERE phone IS NULL;

-- A7. Checkout before checkin (booking 3) or zero-night stay (booking 4).
--     App bug: date-range validation missing on the server; date picker allows reversed range.
--     Prevent: CHECK (checkout > checkin).
SELECT id, room_id, checkin, checkout, checkout - checkin AS nights
FROM bookings WHERE checkout <= checkin;

-- A8. Overlapping active bookings in the same room (bookings 1 and 2 share room 1 on 12-13 March) - a double booking.
--     App bug: availability check is not atomic / not inclusive of partial overlaps.
--     Prevent: EXCLUDE USING gist (room_id WITH =, daterange(checkin, checkout) WITH &&) WHERE (status <> 'cancelled') (needs btree_gist).
SELECT a.id AS booking_a, b.id AS booking_b, a.room_id,
       GREATEST(a.checkin, b.checkin) AS overlap_from,
       LEAST(a.checkout, b.checkout)  AS overlap_to
FROM bookings a
JOIN bookings b ON a.room_id = b.room_id AND a.id < b.id
WHERE LOWER(a.status) <> 'cancelled' AND LOWER(b.status) <> 'cancelled'
  AND a.checkin < b.checkout AND b.checkin < a.checkout
  AND a.checkout > a.checkin AND b.checkout > b.checkin;

-- A9. Booking points to a room that does not exist (booking 6 -> room 9).
--     App bug: room deleted without handling its bookings, or room id taken from the request unchecked.
--     Prevent: FOREIGN KEY (room_id) REFERENCES rooms(id).
SELECT b.id, b.room_id FROM bookings b
LEFT JOIN rooms r ON r.id = b.room_id WHERE r.id IS NULL;

-- A10. Booking points to a guest that does not exist (booking 7 -> guest 42).
--      App bug: guest deleted/merged without updating bookings.
--      Prevent: FOREIGN KEY (guest_id) REFERENCES guests(id).
SELECT b.id, b.guest_id FROM bookings b
LEFT JOIN guests g ON g.id = b.guest_id WHERE g.id IS NULL;

-- A11. Booking created after its stay had already started (booking 5: checkin 10 Feb, created 20 Feb).
--      App bug: no check that checkin is today or later (or back-dated admin entry without audit).
--      Prevent: CHECK (checkin >= created_at::date) - or allow only via a flagged admin path.
SELECT id, checkin, created_at FROM bookings WHERE checkin < created_at::date;

-- A12. Inconsistent status values ('Confirmed' vs 'confirmed') - breaks every status filter that is case-sensitive.
--      App bug: free-text status written by different code paths.
--      Prevent: CHECK (status IN ('confirmed','cancelled', ...)) or a Postgres ENUM.
SELECT status, COUNT(*) FROM bookings GROUP BY status ORDER BY status;

-- A13. Total price does not equal nights x room price (booking 8: 3 x 6500 = 19500, stored 21000).
--      App bug: price computed on the client and trusted by the server, or not recalculated after a date change.
--      Prevent: compute total on the server; CHECK via trigger comparing to nights x price.
SELECT b.id, b.room_id, b.checkout - b.checkin AS nights, r.price_per_night,
       (b.checkout - b.checkin) * r.price_per_night AS expected_total, b.totalprice
FROM bookings b JOIN rooms r ON r.id = b.room_id
WHERE b.checkout > b.checkin
  AND r.price_per_night IS NOT NULL
  AND b.totalprice <> (b.checkout - b.checkin) * r.price_per_night;

-- A14. Booking charged more than once (booking 2: two identical captured charges at the same second).
--      App bug: double click / retried request without an idempotency key.
--      Prevent: UNIQUE (booking_id, kind) WHERE status = 'captured', plus idempotency keys on the payment call.
SELECT booking_id, COUNT(*) AS captured_charges, SUM(amount) AS total_captured
FROM payments WHERE kind = 'charge' AND status = 'captured'
GROUP BY booking_id HAVING COUNT(*) > 1;

-- A15. Captured amount differs from the booking total (booking 2 overpaid by duplicate, booking 8 charged 25000 for 21000).
--      App bug: amount sent from the client, or charge not tied to the stored total.
--      Prevent: server-side amount; trigger/CHECK that captured sum <= totalprice.
SELECT b.id, b.totalprice, SUM(p.amount) AS captured
FROM bookings b JOIN payments p ON p.booking_id = b.id AND p.status = 'captured'
GROUP BY b.id, b.totalprice HAVING SUM(p.amount) <> b.totalprice;

-- A16. Payment for a booking that does not exist (payment 7 -> booking 15) - money taken with nothing to show for it.
--      App bug: booking rolled back after payment succeeded (no transaction across both).
--      Prevent: FOREIGN KEY (booking_id) REFERENCES bookings(id).
SELECT p.* FROM payments p
LEFT JOIN bookings b ON b.id = p.booking_id WHERE b.id IS NULL;

-- A17. Cancelled booking still holds a captured payment and no refund (booking 9).
--      App bug: cancel flow changes status but never triggers the refund.
--      Prevent: business rule / trigger: cancelling requires a matching refund row (kind = 'refund').
SELECT b.id, b.status, SUM(p.amount) FILTER (WHERE p.kind='charge' AND p.status='captured') AS captured,
       SUM(p.amount) FILTER (WHERE p.kind='refund') AS refunded
FROM bookings b JOIN payments p ON p.booking_id = b.id
WHERE LOWER(b.status) = 'cancelled'
GROUP BY b.id, b.status;

-- A18. depositpaid = TRUE but no captured payment exists (booking 11: payment failed; booking 7: no payment row at all).
--      App bug: flag set before the payment result comes back, not reverted on failure.
--      Prevent: derive depositpaid from payments (view) instead of storing it.
SELECT b.id, b.depositpaid, b.status
FROM bookings b
WHERE b.depositpaid
  AND NOT EXISTS (SELECT 1 FROM payments p WHERE p.booking_id = b.id AND p.status = 'captured');

-- A19. Confirmed bookings with no deposit paid (bookings 3, 4, 10) - confirm whether the business allows this.
--      App bug: booking confirmed without waiting for payment.
--      Prevent: CHECK (NOT (status = 'confirmed' AND NOT depositpaid)) if deposit is mandatory.
SELECT id, status, depositpaid FROM bookings
WHERE LOWER(status) = 'confirmed' AND NOT depositpaid;

-- A20. Payment recorded before its booking existed (payment 9 at 08:40, booking 6 created 08:45).
--      App bug: clock skew between services, or booking timestamp set at a later step.
--      Prevent: single DB clock (DEFAULT now()); trigger CHECK paid_at >= booking.created_at.
SELECT p.id AS payment_id, p.paid_at, b.id AS booking_id, b.created_at
FROM payments p JOIN bookings b ON b.id = p.booking_id
WHERE p.paid_at < b.created_at;

-- A21. Guest record created after their own booking and message (guest 8 created 25 Feb, booked and messaged 22 Feb).
--      App bug: created_at overwritten on profile update, or guest re-created.
--      Prevent: created_at DEFAULT now() and immutable (no UPDATE allowed via trigger).
SELECT g.id, g.created_at, MIN(b.created_at) AS first_booking
FROM guests g JOIN bookings b ON b.guest_id = g.id
GROUP BY g.id, g.created_at HAVING MIN(b.created_at)::date < g.created_at;

-- A22. Message from a guest that does not exist (message 3 -> guest 99), and it is an unread refund request.
--      App bug: guest deleted while messages remain.
--      Prevent: FOREIGN KEY (guest_id) REFERENCES guests(id).
SELECT m.* FROM messages m
LEFT JOIN guests g ON g.id = m.guest_id WHERE g.id IS NULL;

-- A23. Booking in a room too small for the room's stated use is not checkable: bookings store no guest count.
--      (Schema gap, not a data row - note it in the report as a question for the product owner.)
