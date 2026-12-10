-- ============================================================
--  WHEELN — Event check-in (part B): the Feed post
--
--  Scanning an event QR code now also makes a post on the Feed. It has no
--  photo and no ratings; the app shows the event badge in the photo's place.
--
--  1. posts.photo_url, star_rating and difficulty_rating may be empty, but only
--     for an event post. A post is either a complete normal check-in or an
--     event check-in (rule posts_normal_or_event).
--  2. posts.event_name: the event's name, saved on the post when it is made
--     (people cannot read the events table). Like is_event_checkin and
--     event_id, the app can never set it: the insert guard blanks it and the
--     update guard refuses changes.
--  3. Event posts do not count in a place's numbers (they have no place) or in
--     the person's check-in count (that number counts real visits). The two
--     counter triggers skip them.
--  4. checkin_to_event() now makes the post in the same step, links the badge
--     and the event check-in to it, and returns post_id too.
--
--  An event post is shown on the Feed and on profiles; it never has a place, so
--  place pages never show it. Delete it with delete_my_post as usual (the badge
--  stays and the event cannot be scanned again).
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

ALTER TABLE public.posts ALTER COLUMN photo_url DROP NOT NULL;
ALTER TABLE public.posts ALTER COLUMN star_rating DROP NOT NULL;
ALTER TABLE public.posts ALTER COLUMN difficulty_rating DROP NOT NULL;
ALTER TABLE public.posts ADD COLUMN IF NOT EXISTS event_name TEXT;

ALTER TABLE public.posts DROP CONSTRAINT IF EXISTS posts_normal_or_event;
ALTER TABLE public.posts ADD CONSTRAINT posts_normal_or_event CHECK (
  is_event_checkin
  OR (photo_url IS NOT NULL AND star_rating IS NOT NULL AND difficulty_rating IS NOT NULL)
);

-- Insert guard: the app cannot make an event post
CREATE OR REPLACE FUNCTION public.guard_post_insert()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    NEW.like_count       := 0;
    NEW.comment_count    := 0;
    NEW.is_deleted       := false;
    NEW.is_event_checkin := false;  -- event check-ins come from a server function
    NEW.event_id         := NULL;
    NEW.event_name       := NULL;
  END IF;
  RETURN NEW;
END;
$$;

-- Update guard: the app can only change the message (or delete, softly)
CREATE OR REPLACE FUNCTION public.guard_post_update()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    IF NEW.id               IS DISTINCT FROM OLD.id
    OR NEW.user_id          IS DISTINCT FROM OLD.user_id
    OR NEW.location_id      IS DISTINCT FROM OLD.location_id
    OR NEW.photo_url        IS DISTINCT FROM OLD.photo_url
    OR NEW.star_rating      IS DISTINCT FROM OLD.star_rating
    OR NEW.difficulty_rating IS DISTINCT FROM OLD.difficulty_rating
    OR NEW.is_event_checkin IS DISTINCT FROM OLD.is_event_checkin
    OR NEW.event_id         IS DISTINCT FROM OLD.event_id
    OR NEW.event_name       IS DISTINCT FROM OLD.event_name
    OR NEW.like_count       IS DISTINCT FROM OLD.like_count
    OR NEW.comment_count    IS DISTINCT FROM OLD.comment_count
    OR NEW.checkin_lat      IS DISTINCT FROM OLD.checkin_lat
    OR NEW.checkin_lng      IS DISTINCT FROM OLD.checkin_lng
    OR NEW.created_at       IS DISTINCT FROM OLD.created_at
    THEN
      RAISE EXCEPTION 'Only the message of a post can be edited';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

-- Counters: event posts are not place visits
CREATE OR REPLACE FUNCTION public.trg_post_insert()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  IF NEW.is_event_checkin THEN
    RETURN NEW;
  END IF;

  IF NEW.location_id IS NOT NULL THEN
    UPDATE public.locations
    SET
      total_checkins = total_checkins + 1,
      avg_rating     = (
        SELECT ROUND(AVG(star_rating)::NUMERIC, 2)
        FROM public.posts
        WHERE location_id = NEW.location_id AND is_deleted = false
      ),
      avg_difficulty = (
        SELECT ROUND(AVG(difficulty_rating)::NUMERIC, 2)
        FROM public.posts
        WHERE location_id = NEW.location_id AND is_deleted = false
      )
    WHERE id = NEW.location_id;
  END IF;

  UPDATE public.users
  SET total_checkins = total_checkins + 1
  WHERE id = NEW.user_id;

  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_post_soft_delete()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER AS $$
BEGIN
  IF OLD.is_deleted = false AND NEW.is_deleted = true THEN
    IF NEW.is_event_checkin THEN
      RETURN NEW;
    END IF;

    IF NEW.location_id IS NOT NULL THEN
      UPDATE public.locations
      SET
        total_checkins = GREATEST(total_checkins - 1, 0),
        avg_rating     = COALESCE((
          SELECT ROUND(AVG(star_rating)::NUMERIC, 2)
          FROM public.posts
          WHERE location_id = NEW.location_id AND is_deleted = false
        ), 0),
        avg_difficulty = COALESCE((
          SELECT ROUND(AVG(difficulty_rating)::NUMERIC, 2)
          FROM public.posts
          WHERE location_id = NEW.location_id AND is_deleted = false
        ), 0)
      WHERE id = NEW.location_id;
    END IF;

    UPDATE public.users
    SET total_checkins = GREATEST(total_checkins - 1, 0)
    WHERE id = NEW.user_id;
  END IF;
  RETURN NEW;
END;
$$;

-- The scan now also makes the Feed post
CREATE OR REPLACE FUNCTION public.checkin_to_event(p_event_id UUID)
RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_me     UUID;
  v_event  public.events%ROWTYPE;
  v_today  DATE := (now() AT TIME ZONE 'America/New_York')::date;
  v_badge  public.badge_definitions%ROWTYPE;
  v_post   UUID;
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

  PERFORM pg_advisory_xact_lock(hashtext(v_me::text || p_event_id::text));
  IF EXISTS (SELECT 1 FROM public.event_checkins WHERE user_id = v_me AND event_id = p_event_id) THEN
    RAISE EXCEPTION 'You already checked in to this event';
  END IF;

  -- The Feed post: no photo, no ratings, no place
  INSERT INTO public.posts (user_id, is_event_checkin, event_id, event_name)
  VALUES (v_me, true, p_event_id, v_event.event_name)
  RETURNING id INTO v_post;

  INSERT INTO public.event_checkins (user_id, event_id, post_id) VALUES (v_me, p_event_id, v_post);
  UPDATE public.events SET qr_scan_count = qr_scan_count + 1 WHERE id = p_event_id;

  IF v_event.badge_id IS NOT NULL THEN
    SELECT * INTO v_badge FROM public.badge_definitions
      WHERE id = v_event.badge_id AND is_active;
    IF FOUND THEN
      INSERT INTO public.user_badges (user_id, badge_id, post_id)
      VALUES (v_me, v_badge.id, v_post)
      ON CONFLICT (user_id, badge_id) DO NOTHING;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'event_name', v_event.event_name,
    'post_id', v_post,
    'badge', CASE WHEN v_badge.id IS NULL THEN NULL
                  ELSE jsonb_build_object('id', v_badge.id, 'name', v_badge.name,
                                          'description', v_badge.description) END
  );
END;
$$;

REVOKE ALL ON FUNCTION public.checkin_to_event(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.checkin_to_event(UUID) TO authenticated;
