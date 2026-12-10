-- ============================================================
--  WHEELN — one check-in per place per day
--
--  Rule: you can check in at the same place once per Eastern-time day (the
--  same day boundary the badge counts use). Other places the same day are
--  fine. A check-in you deleted does not count, so a mistake can be redone.
--
--  1. checked_in_today(place id): true if the signed-in person already has a
--     check-in at that place today. The app asks this BEFORE uploading the
--     photo, so a refused check-in does not leave a photo behind.
--  2. create_checkin() is replaced with the same function plus this rule, so
--     the rule cannot be skipped by the app.
--
--  Runs as the signed-in person (SECURITY INVOKER), so it only looks at
--  posts they are allowed to see (their own). Safe to re-run.
-- ============================================================

CREATE OR REPLACE FUNCTION public.checked_in_today(p_location_id UUID)
RETURNS BOOLEAN
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.posts p
    WHERE p.user_id = public.current_user_id()
      AND p.location_id = p_location_id
      AND p.is_deleted = false
      AND (p.created_at AT TIME ZONE 'America/New_York')::date
          = (now() AT TIME ZONE 'America/New_York')::date
  );
$$;

REVOKE ALL ON FUNCTION public.checked_in_today(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.checked_in_today(UUID) TO authenticated;

CREATE OR REPLACE FUNCTION public.create_checkin(
  p_location_id       UUID,
  p_photo_url         TEXT,
  p_message           TEXT,
  p_star_rating       INTEGER,
  p_difficulty_rating INTEGER,
  p_trails            JSONB DEFAULT '[]'::jsonb
) RETURNS UUID
LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
DECLARE
  v_me      UUID;
  v_post    UUID;
  v_trail   JSONB;
  v_stars   INTEGER;
  v_diff    INTEGER;
BEGIN
  v_me := public.current_user_id();
  IF v_me IS NULL THEN
    RAISE EXCEPTION 'Sign in to check in';
  END IF;
  IF p_location_id IS NULL THEN
    RAISE EXCEPTION 'Pick a place first';
  END IF;
  IF p_photo_url IS NULL OR btrim(p_photo_url) = '' THEN
    RAISE EXCEPTION 'Add a photo first';
  END IF;
  IF p_star_rating IS NULL OR p_star_rating NOT BETWEEN 1 AND 5
     OR p_difficulty_rating IS NULL OR p_difficulty_rating NOT BETWEEN 1 AND 5 THEN
    RAISE EXCEPTION 'Overall stars and difficulty must be 1 to 5';
  END IF;

  IF p_trails IS NULL THEN
    p_trails := '[]'::jsonb;
  END IF;
  IF jsonb_typeof(p_trails) <> 'array' THEN
    RAISE EXCEPTION 'Trails must be a list';
  END IF;
  IF jsonb_array_length(p_trails) > 10 THEN
    RAISE EXCEPTION 'You can add up to 10 trails to one check-in';
  END IF;

  -- One check-in per person per place per Eastern-time day (the same day
  -- boundary the badges use). The lock stops two taps at once from both passing.
  PERFORM pg_advisory_xact_lock(hashtext(v_me::text || p_location_id::text));
  IF public.checked_in_today(p_location_id) THEN
    RAISE EXCEPTION 'You already checked in here today. Come back tomorrow!';
  END IF;

  INSERT INTO public.posts
    (user_id, location_id, photo_url, message, star_rating, difficulty_rating)
  VALUES
    (v_me, p_location_id, p_photo_url, NULLIF(btrim(p_message), ''),
     p_star_rating, p_difficulty_rating)
  RETURNING id INTO v_post;

  FOR v_trail IN SELECT value FROM jsonb_array_elements(p_trails) LOOP
    IF (v_trail ->> 'course_id') IS NULL THEN
      RAISE EXCEPTION 'Each trail needs a trail id';
    END IF;
    v_stars := (v_trail ->> 'star_rating')::integer;
    v_diff  := (v_trail ->> 'difficulty_rating')::integer;
    IF v_stars IS NULL OR v_stars NOT BETWEEN 1 AND 5
       OR v_diff IS NULL OR v_diff NOT BETWEEN 1 AND 5 THEN
      RAISE EXCEPTION 'Each trail needs stars and difficulty from 1 to 5';
    END IF;

    INSERT INTO public.post_courses (post_id, course_id, star_rating, difficulty_rating)
    VALUES (v_post, (v_trail ->> 'course_id')::uuid, v_stars, v_diff);
  END LOOP;

  RETURN v_post;
END;
$$;

REVOKE ALL ON FUNCTION public.create_checkin(UUID, TEXT, TEXT, INTEGER, INTEGER, JSONB)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_checkin(UUID, TEXT, TEXT, INTEGER, INTEGER, JSONB)
  TO authenticated;
