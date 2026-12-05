-- ============================================================
--  WHEELN — "Places for you" recommendations
--
--  my_recommendations() returns up to 3 places the signed-in person has not
--  checked in at, for the Feed's "Places for you" strip.
--
--  How it picks (a plain query, no AI):
--    * Your history is your check-ins that are not deleted.
--    * A place scores more when its type is one you check in at a lot (up to 4),
--      when it is in a state you check in at (up to 2), when the community rates
--      it (up to 3, only once it has 3+ check-ins) and when it is busy (up to 1).
--    * Highest score first. Ties are shuffled once a day so the same unrated
--      places do not always win.
--    * With no check-ins yet, only places that already have check-ins are offered.
--  matches_type / matches_state tell the app which reason to show.
--
--  It runs as the signed-in person (SECURITY INVOKER), so the usual read rules
--  apply. Nothing is stored. Safe to re-run. Paste into the Supabase SQL editor
--  and run once.
-- ============================================================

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
