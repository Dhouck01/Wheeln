-- ============================================================
--  WHEELN — One friend record per pair of people
--
--  The table already refuses the same request twice (A to B). It did not
--  refuse A to B together with B to A, which would count as two friends
--  toward badges. This allows one record per pair, whoever sent it.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
--  If it fails with "could not create unique index", a doubled pair already
--  exists; nothing is changed, and it has to be tidied up first.
-- ============================================================

CREATE UNIQUE INDEX IF NOT EXISTS friends_one_per_pair
  ON public.friends (LEAST(requester_id, addressee_id), GREATEST(requester_id, addressee_id));
