-- ============================================================
--  WHEELN — Event check-in by QR code (part A: scan, record, badge)
--
--  An organizer's QR code holds the text  wheeln://event/<event id>.
--  The app reads it and calls checkin_to_event(<event id>).
--
--  1. events.badge_id: the badge an event hands out (a row in
--     badge_definitions with category 'event'). Optional: with none, the scan
--     is recorded and no badge is shown.
--  2. checkin_to_event(event id): runs as the owner (SECURITY DEFINER),
--     because people cannot read the events table. It checks:
--       signed in, not suspended, the event exists and is 'active',
--       today (Eastern time) is the event day or the day after,
--       the QR code has not expired, and this person has not scanned before.
--     Then it records the check-in in event_checkins, adds 1 to the event's
--     scan count and gives the badge. It returns only the event name and badge
--     (never the organizer's email or Stripe details), as JSON:
--       {"event_name": "...", "badge": {"id": "...", "name": "...", "description": "..."} or null}
--     Errors are written to be shown to people.
--  3. admin_set_event_badge(event id, name, description): SQL editor only.
--     Makes the badge and links it to the event. The organizer portal will call it.
--
--  Event badges are one-off badges (no ladder), so they show under Special on
--  the Badges screen and survive admin_recompute_badges (it only wipes ladders).
--
--  HOW TO MAKE A TEST EVENT (SQL editor):
--    INSERT INTO public.events (organizer_email, event_name, event_date, package_type, status)
--    VALUES ('test@example.invalid', 'Zz Test Event',
--            (now() AT TIME ZONE 'America/New_York')::date, 'starter', 'active')
--    RETURNING id;
--    SELECT public.admin_set_event_badge('<that id>', 'Zz Test Event', 'Attended the Zz Test Event.');
--  Close it:  UPDATE public.events SET status = 'cancelled' WHERE id = '<id>';
--  Remove it: DELETE FROM public.events WHERE id = '<id>';  (people who scanned lose the scan record)
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

ALTER TABLE public.events
  ADD COLUMN IF NOT EXISTS badge_id UUID REFERENCES public.badge_definitions (id) ON DELETE SET NULL;

CREATE OR REPLACE FUNCTION public.checkin_to_event(p_event_id UUID)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_me     UUID;
  v_event  public.events%ROWTYPE;
  v_today  DATE := (now() AT TIME ZONE 'America/New_York')::date;
  v_badge  public.badge_definitions%ROWTYPE;
BEGIN
  v_me := public.current_user_id();
  IF v_me IS NULL THEN
    RAISE EXCEPTION 'Sign in to check in to an event';
  END IF;
  IF public.am_i_suspended() THEN
    RAISE EXCEPTION 'Your account cannot check in right now';
  END IF;
  IF p_event_id IS NULL THEN
    RAISE EXCEPTION 'That QR code is not a Wheeln event';
  END IF;

  SELECT * INTO v_event FROM public.events WHERE id = p_event_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'That QR code is not a Wheeln event';
  END IF;
  IF v_event.status <> 'active' THEN
    RAISE EXCEPTION 'This event is not open for check-ins';
  END IF;
  IF v_event.expires_at IS NOT NULL AND v_event.expires_at <= now() THEN
    RAISE EXCEPTION 'This event has ended';
  END IF;
  IF v_today < v_event.event_date THEN
    RAISE EXCEPTION 'This event has not started yet. Check in on %',
      to_char(v_event.event_date, 'FMMon FMDD');
  END IF;
  IF v_today > v_event.event_date + 1 THEN
    RAISE EXCEPTION 'This event has ended';
  END IF;

  -- One check-in per person per event (the table also enforces it)
  PERFORM pg_advisory_xact_lock(hashtext(v_me::text || p_event_id::text));
  IF EXISTS (SELECT 1 FROM public.event_checkins WHERE user_id = v_me AND event_id = p_event_id) THEN
    RAISE EXCEPTION 'You already checked in to this event';
  END IF;

  INSERT INTO public.event_checkins (user_id, event_id) VALUES (v_me, p_event_id);
  UPDATE public.events SET qr_scan_count = qr_scan_count + 1 WHERE id = p_event_id;

  IF v_event.badge_id IS NOT NULL THEN
    SELECT * INTO v_badge FROM public.badge_definitions
      WHERE id = v_event.badge_id AND is_active;
    IF FOUND THEN
      INSERT INTO public.user_badges (user_id, badge_id)
      VALUES (v_me, v_badge.id)
      ON CONFLICT (user_id, badge_id) DO NOTHING;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'event_name', v_event.event_name,
    'badge', CASE WHEN v_badge.id IS NULL THEN NULL
                  ELSE jsonb_build_object('id', v_badge.id, 'name', v_badge.name,
                                          'description', v_badge.description) END
  );
END;
$$;

REVOKE ALL ON FUNCTION public.checkin_to_event(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.checkin_to_event(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_set_event_badge(
  p_event_id UUID, p_name TEXT, p_description TEXT
) RETURNS UUID
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_badge UUID;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.events WHERE id = p_event_id) THEN
    RAISE EXCEPTION 'No such event';
  END IF;
  INSERT INTO public.badge_definitions
    (slug, name, description, category, threshold_type, threshold_value, is_active)
  VALUES
    ('event_' || replace(p_event_id::text, '-', ''), p_name, p_description, 'event', 'manual', NULL, true)
  ON CONFLICT (slug) DO UPDATE
    SET name = EXCLUDED.name, description = EXCLUDED.description
  RETURNING id INTO v_badge;
  UPDATE public.events SET badge_id = v_badge WHERE id = p_event_id;
  RETURN v_badge;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_set_event_badge(UUID, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_event_badge(UUID, TEXT, TEXT) TO service_role;
