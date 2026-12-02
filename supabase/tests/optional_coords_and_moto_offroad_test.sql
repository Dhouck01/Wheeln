-- ============================================================
--  WHEELN — Test for 20261120000000_optional_coords_and_moto_offroad.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should say PASS. Nothing the test does is saved.
-- ============================================================

DO $$
DECLARE
  v_user  uuid := gen_random_uuid();
  v_auth  uuid := gen_random_uuid();
  v_place uuid := gen_random_uuid();
  res     text := '';
  ok      boolean;

BEGIN
  INSERT INTO public.users (id, auth_id, email, username, display_name)
  VALUES (v_user, v_auth, 'zz-moto@example.invalid', 'zz_moto', 'Zz Moto');

  INSERT INTO public.locations (id, name, type, state, admin_approved)
  VALUES (v_place, 'Zz Moto Track', 'moto_track', 'TN', true);
  res := res || E'\nPASS: a place saves without coordinates';

  SELECT count(*) = 2 INTO ok FROM public.badge_ladders
  WHERE slug IN ('offroad_visits', 'offroad_venues') AND 'moto_track' = ANY (location_types);
  res := res || E'\n' || CASE WHEN ok THEN 'PASS' ELSE 'FAIL' END || ': both off-road ladders include motocross';

  SELECT count(*) = 0 INTO ok FROM public.badge_ladders
  WHERE slug IN ('road_visits', 'road_venues') AND 'moto_track' = ANY (location_types);
  res := res || E'\n' || CASE WHEN ok THEN 'PASS' ELSE 'FAIL' END || ': neither road ladder includes motocross';

  -- check in as the test user, the same way the app does
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_auth, 'role', 'authenticated')::text, true);
  SET LOCAL ROLE authenticated;
  PERFORM public.create_checkin(v_place, 'https://example.invalid/m.jpg', 'zz-moto', 4, 3, '[]'::jsonb);
  RESET ROLE;

  SELECT EXISTS (SELECT 1 FROM public.user_badges ub
                 JOIN public.badge_definitions bd ON bd.id = ub.badge_id
                 WHERE ub.user_id = v_user AND bd.slug = 'offroad_visits_1') INTO ok;
  res := res || E'\n' || CASE WHEN ok THEN 'PASS' ELSE 'FAIL' END || ': a motocross check-in earns Dirt level 1';

  SELECT NOT EXISTS (SELECT 1 FROM public.user_badges ub
                     JOIN public.badge_definitions bd ON bd.id = ub.badge_id
                     WHERE ub.user_id = v_user AND bd.slug = 'road_visits_1') INTO ok;
  res := res || E'\n' || CASE WHEN ok THEN 'PASS' ELSE 'FAIL' END || ': and does not earn Asphalt level 1';

  RAISE EXCEPTION E'TEST REPORT (this error is on purpose, nothing was saved).%', res;
END;
$$;
