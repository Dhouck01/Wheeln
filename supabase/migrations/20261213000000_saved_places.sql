-- ============================================================
--  WHEELN — "I want to go!" saved places
--
--  * saved_places: a private list of places each person wants to visit.
--    Only you can see, add or remove your own rows. Nobody else can see it.
--  * Only approved places can be saved. Max 200 per person. Saving twice
--    does nothing new (it is refused as a duplicate, which the app ignores).
--  * A place that gets hidden later (closed) simply stops showing in lists,
--    because the app joins to places and hidden ones cannot be read.
--  * Deleting an account removes the list (cascades from users).
--  * my_recommendations() now skips places you have saved.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.saved_places (
  user_id     uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  location_id uuid NOT NULL REFERENCES public.locations (id) ON DELETE CASCADE,
  created_at  timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, location_id)
);

CREATE INDEX IF NOT EXISTS idx_saved_places_user ON public.saved_places (user_id, created_at DESC);

ALTER TABLE public.saved_places ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "saved_places: read own"   ON public.saved_places;
DROP POLICY IF EXISTS "saved_places: insert own" ON public.saved_places;
DROP POLICY IF EXISTS "saved_places: delete own" ON public.saved_places;

CREATE POLICY "saved_places: read own"
  ON public.saved_places FOR SELECT
  TO authenticated
  USING (user_id = public.current_user_id());

CREATE POLICY "saved_places: insert own"
  ON public.saved_places FOR INSERT
  TO authenticated
  WITH CHECK (
    user_id = public.current_user_id()
    AND EXISTS (SELECT 1 FROM public.locations l
                 WHERE l.id = saved_places.location_id AND l.admin_approved = true)
  );

CREATE POLICY "saved_places: delete own"
  ON public.saved_places FOR DELETE
  TO authenticated
  USING (user_id = public.current_user_id());

-- No edits at all: a row is either there or not
REVOKE UPDATE ON public.saved_places FROM authenticated, anon;

CREATE OR REPLACE FUNCTION public.guard_saved_place_insert()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    NEW.created_at := now();
    IF (SELECT count(*) FROM public.saved_places WHERE user_id = NEW.user_id) >= 200 THEN
      RAISE EXCEPTION 'You can save up to 200 places. Remove one first';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_saved_place_insert ON public.saved_places;
CREATE TRIGGER trg_guard_saved_place_insert
  BEFORE INSERT ON public.saved_places
  FOR EACH ROW EXECUTE FUNCTION public.guard_saved_place_insert();

-- Same as before, plus: skip places I saved
CREATE OR REPLACE FUNCTION public.my_recommendations()
RETURNS TABLE (
  id             uuid,
  name           text,
  type           text,
  city           text,
  state          text,
  avg_rating     numeric,
  total_checkins integer,
  matches_type   boolean,
  matches_state  boolean
)
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
  WITH me AS (
    SELECT public.current_user_id() AS id
  ),
  mine AS (
    SELECT p.location_id, l.type, l.state
      FROM public.posts p
      JOIN me ON p.user_id = me.id
      JOIN public.locations l ON l.id = p.location_id
     WHERE p.is_deleted = false
  ),
  totals  AS (SELECT count(*)::numeric AS n FROM mine),
  type_n  AS (SELECT type,  count(*)::numeric AS n FROM mine GROUP BY type),
  state_n AS (SELECT state, count(*)::numeric AS n FROM mine WHERE state IS NOT NULL GROUP BY state),
  scored AS (
    SELECT l.id, l.name, l.type::text AS type, l.city, l.state, l.avg_rating, l.total_checkins,
           (tn.n IS NOT NULL) AS matches_type,
           (sn.n IS NOT NULL) AS matches_state,
           coalesce(tn.n / NULLIF(t.n, 0), 0) * 4
         + coalesce(sn.n / NULLIF(t.n, 0), 0) * 2
         + CASE WHEN l.total_checkins >= 3 THEN l.avg_rating / 5 * 3 ELSE 0 END
         + least(l.total_checkins, 10) / 10.0 AS score
      FROM public.locations l
      CROSS JOIN totals t
      LEFT JOIN type_n  tn ON tn.type  = l.type
      LEFT JOIN state_n sn ON sn.state = l.state
     WHERE l.admin_approved = true
       AND NOT EXISTS (SELECT 1 FROM mine m WHERE m.location_id = l.id)
       AND NOT EXISTS (SELECT 1 FROM public.saved_places sp, me
                        WHERE sp.location_id = l.id AND sp.user_id = me.id)
       AND (t.n > 0 OR l.total_checkins > 0)
  )
  SELECT s.id, s.name, s.type, s.city, s.state, s.avg_rating, s.total_checkins,
         s.matches_type, s.matches_state
    FROM scored s
   ORDER BY s.score DESC, md5(s.id::text || current_date::text), s.id
   LIMIT 3
$$;

REVOKE ALL ON FUNCTION public.my_recommendations() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.my_recommendations() TO authenticated;
