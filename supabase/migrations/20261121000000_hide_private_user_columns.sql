-- ============================================================
--  WHEELN — Hide private columns on `users`
--
--  1. App users can no longer read email, subscription_status,
--     revenuecat_user_id, is_suspended, username_changed_at or updated_at.
--     Signed-out visitors can read nothing from `users`.
--  2. The trail guard asks a protected function about suspension.
--  3. The email saved on a new profile comes from the login, not the app.
--  4. Organizer rules match the login's email.
--
--  BEFORE THE ORGANIZER PORTAL OPENS: turn Supabase email confirmation ON,
--  otherwise a login's email is not proven to belong to that person.
--
--  A column added to `users` later is hidden until you GRANT SELECT on it.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

-- 2. (first, so adding trails keeps working)
CREATE OR REPLACE FUNCTION public.am_i_suspended()
RETURNS BOOLEAN LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE((SELECT is_suspended FROM public.users WHERE auth_id = auth.uid()), false)
$$;
REVOKE ALL ON FUNCTION public.am_i_suspended() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.am_i_suspended() TO authenticated;

CREATE OR REPLACE FUNCTION public.guard_course_insert()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_me UUID;
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    v_me := public.current_user_id();
    IF v_me IS NULL THEN
      RAISE EXCEPTION 'Sign in to add a trail or course';
    END IF;
    IF public.am_i_suspended() THEN
      RAISE EXCEPTION 'Your account cannot add trails or courses right now';
    END IF;
    IF public.recent_course_adds_by_me() >= 5 THEN
      RAISE EXCEPTION 'You can add up to 5 new trails or courses in 24 hours. Try again later.';
    END IF;
    NEW.created_by_user_id := v_me;
    NEW.status             := 'pending';
    NEW.avg_rating         := 0;
    NEW.avg_difficulty     := 0;
    NEW.total_checkins     := 0;
    NEW.admin_notes        := NULL;
  END IF;
  RETURN NEW;
END;
$$;

-- 1. Column permissions
REVOKE SELECT ON public.users FROM PUBLIC, anon, authenticated;
GRANT SELECT (
  id, auth_id, username, display_name, avatar_url, bio, vehicle_types,
  home_region, total_checkins, badge_count, is_private, created_at
) ON public.users TO authenticated;

-- 3. Profile email always matches the login
CREATE OR REPLACE FUNCTION public.guard_user_email()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    NEW.email := auth.jwt() ->> 'email';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_user_email ON public.users;
CREATE TRIGGER trg_guard_user_email
  BEFORE INSERT ON public.users
  FOR EACH ROW EXECUTE FUNCTION public.guard_user_email();

-- 4. Organizer rules
DROP POLICY IF EXISTS "events: organizer read" ON public.events;
CREATE POLICY "events: organizer read"
  ON public.events FOR SELECT
  USING (lower(organizer_email) = lower(auth.jwt() ->> 'email'));

DROP POLICY IF EXISTS "organizer_orders: organizer read" ON public.organizer_orders;
CREATE POLICY "organizer_orders: organizer read"
  ON public.organizer_orders FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.events e
      WHERE e.id = organizer_orders.event_id
        AND lower(e.organizer_email) = lower(auth.jwt() ->> 'email')
    )
  );
