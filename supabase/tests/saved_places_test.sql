-- ============================================================
--  WHEELN — Test for 20261213000000_saved_places.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved.
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();
  v_hist   uuid := gen_random_uuid();  -- A has checked in here
  v_target uuid := gen_random_uuid();  -- matches A's history, so it is the top pick
  v_other  uuid := gen_random_uuid();
  v_hid    uuid := gen_random_uuid();  -- hidden place
  v_save   text := 'INSERT INTO public.saved_places (user_id, location_id) VALUES (%L, %L)';
  steps    text[];
  i        integer;
  v_label  text;
  v_sql    text;
  v_exp    text;
  v_bool   boolean;
  v_pass   integer := 0;
  v_bad    integer := 0;
  res      text := '';
BEGIN
  INSERT INTO public.users (id, auth_id, email, username, display_name) VALUES
    (v_a, v_a_auth, 'zz-sav-a@example.invalid', 'zz_sav_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-sav-b@example.invalid', 'zz_sav_b', 'Zz B');
  INSERT INTO public.locations (id, name, type, state, admin_approved) VALUES
    (v_hist,   'Zz History Ride', 'gravel_ride', 'ZZ', true),
    (v_target, 'Zz Target Ride',  'gravel_ride', 'ZZ', true),
    (v_other,  'Zz Other Ride',   'gravel_ride', 'ZZ', true),
    (v_hid,    'Zz Hidden Ride',  'gravel_ride', 'ZZ', false);
  INSERT INTO public.posts (user_id, location_id, photo_url, star_rating, difficulty_rating)
    VALUES (v_a, v_hist, 'https://example.invalid/1.jpg', 4, 3);

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'ROLE', 'a', '',
    'a matching place is recommended to A before anything is saved',
      format($q$SELECT EXISTS (SELECT 1 FROM public.my_recommendations() WHERE id IN (%L, %L))$q$, v_target, v_other), 'TRUE',
    'A can save a place',
      format(v_save, v_a, v_target), '',
    'saving the same place twice is refused as a duplicate',
      format(v_save, v_a, v_target), 'duplicate key',
    'A can read their saved place',
      $q$SELECT count(*) = 1 FROM public.saved_places$q$, 'TRUE',
    'the list joined to places shows it',
      $q$SELECT count(*) = 1 FROM public.saved_places s JOIN public.locations l ON l.id = s.location_id$q$, 'TRUE',
    'a saved place is no longer recommended',
      format($q$SELECT NOT EXISTS (SELECT 1 FROM public.my_recommendations() WHERE id = %L)$q$, v_target), 'TRUE',
    'a hidden place cannot be saved',
      format(v_save, v_a, v_hid), 'row-level security',
    'cannot save as someone else',
      format(v_save, v_b, v_other), 'row-level security',
    'a saved row cannot be changed',
      $q$UPDATE public.saved_places SET location_id = location_id$q$, 'permission denied',

    'ROLE', 'b', '',
    'B cannot see A''s list',
      $q$SELECT count(*) = 0 FROM public.saved_places$q$, 'TRUE',
    'B cannot remove A''s saved place',
      $q$DO $x$ DECLARE n integer; BEGIN
           DELETE FROM public.saved_places;
           GET DIAGNOSTICS n = ROW_COUNT;
           IF n > 0 THEN RAISE EXCEPTION 'was removed'; END IF;
         END $x$ $q$, '',

    'ROLE', 'anon', '',
    'signed-out visitors cannot see saved places',
      $q$SELECT count(*) = 0 FROM public.saved_places$q$, 'TRUE',

    'ROLE', 'admin', '',
    'hide the saved place (closed)',
      format($q$UPDATE public.locations SET admin_approved = false WHERE id = %L$q$, v_target), '',
    'ROLE', 'a', '',
    'a hidden place drops off A''s list',
      $q$SELECT count(*) = 0 FROM public.saved_places s JOIN public.locations l ON l.id = s.location_id$q$, 'TRUE',

    'ROLE', 'a', '',
    'A can remove a saved place',
      format($q$DELETE FROM public.saved_places WHERE user_id = %L AND location_id = %L$q$, v_a, v_target), '',
    'it is gone',
      $q$SELECT count(*) = 0 FROM public.saved_places$q$, 'TRUE',

    'ROLE', 'admin', '',
    'A now has 200 saved places',
      format($q$INSERT INTO public.saved_places (user_id, location_id)
                SELECT %L, l.id FROM public.locations l WHERE l.admin_approved LIMIT 200$q$, v_a), '',
    'ROLE', 'a', '',
    'a 201st saved place is refused',
      format(v_save, v_a, v_other), 'up to 200',

    'ROLE', 'admin', '',
    'deleting an account removes its saved places',
      format($q$DELETE FROM public.users WHERE id = %L$q$, v_a), '',
    'they are gone',
      format($q$SELECT count(*) = 0 FROM public.saved_places WHERE user_id = %L$q$, v_a), 'TRUE'
  ];

  FOR i IN 0 .. (array_length(steps, 1) / 3 - 1) LOOP
    v_label := steps[i * 3 + 1];
    v_sql   := steps[i * 3 + 2];
    v_exp   := steps[i * 3 + 3];

    IF v_label = 'ROLE' THEN
      RESET ROLE;
      IF v_sql = 'anon' THEN
        PERFORM set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
        SET LOCAL ROLE anon;
      ELSIF v_sql IN ('a', 'b') THEN
        PERFORM set_config('request.jwt.claims', json_build_object(
          'sub', CASE v_sql WHEN 'a' THEN v_a_auth ELSE v_b_auth END,
          'role', 'authenticated')::text, true);
        SET LOCAL ROLE authenticated;
      END IF;
      CONTINUE;
    END IF;

    BEGIN
      IF v_exp = 'TRUE' THEN
        EXECUTE v_sql INTO v_bool;
        IF v_bool IS TRUE THEN
          v_pass := v_pass + 1;  res := res || E'\nPASS: ' || v_label;
        ELSE
          v_bad := v_bad + 1;    res := res || E'\nFAIL (check was not true): ' || v_label;
        END IF;
      ELSE
        EXECUTE v_sql;
        IF v_exp = '' THEN
          v_pass := v_pass + 1;  res := res || E'\nPASS (allowed): ' || v_label;
        ELSE
          v_bad := v_bad + 1;    res := res || E'\nFAIL (was allowed): ' || v_label;
        END IF;
      END IF;
    EXCEPTION WHEN others THEN
      IF v_exp NOT IN ('', 'TRUE') AND SQLERRM LIKE '%' || v_exp || '%' THEN
        v_pass := v_pass + 1;  res := res || E'\nPASS (blocked): ' || v_label;
      ELSE
        v_bad := v_bad + 1;    res := res || E'\nUNEXPECTED ERROR: ' || v_label || ' -> ' || SQLERRM;
      END IF;
    END;
  END LOOP;

  RAISE EXCEPTION E'TEST REPORT (this error is on purpose, nothing was saved). % passed, % need a look.%',
    v_pass, v_bad, res;
END;
$$;
