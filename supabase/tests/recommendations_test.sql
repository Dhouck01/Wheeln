-- ============================================================
--  WHEELN — Test for 20261211000000_recommendations.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved.
--
--  It makes its own people and places. The test places are made so strong
--  (full marks, 10 check-ins) that real places cannot beat them.
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();  -- has history
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();  -- no history
  v_visit  uuid := gen_random_uuid();  -- off-road park, TN: A visited it
  v_new    uuid := gen_random_uuid();  -- off-road park, TN: A has not been (the best pick)
  v_gone   uuid := gen_random_uuid();  -- off-road park, TN: A's only check-in was deleted
  v_hidden uuid := gen_random_uuid();  -- not approved
  v_empty  uuid := gen_random_uuid();  -- approved, no check-ins
  v_has    text := 'SELECT count(*) = 1 FROM public.my_recommendations() WHERE id = %L';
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
    (v_a, v_a_auth, 'zz-rec-a@example.invalid', 'zz_rec_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-rec-b@example.invalid', 'zz_rec_b', 'Zz B');
  INSERT INTO public.locations (id, name, type, state, latitude, longitude, admin_approved) VALUES
    (v_visit,  'Zz Rec Visited', 'off_road_park', 'TN', 36, -84, true),
    (v_new,    'Zz Rec New',     'off_road_park', 'TN', 36, -84, true),
    (v_gone,   'Zz Rec Deleted', 'off_road_park', 'TN', 36, -84, true),
    (v_hidden, 'Zz Rec Hidden',  'off_road_park', 'TN', 36, -84, false),
    (v_empty,  'Zz Rec Empty',   'moto_track',    'KY', 37, -85, true);
  INSERT INTO public.posts (user_id, location_id, photo_url, star_rating, difficulty_rating) VALUES
    (v_a, v_visit, 'https://example.invalid/1.jpg', 4, 3),
    (v_a, v_gone,  'https://example.invalid/2.jpg', 4, 3);
  -- Deleted the way the app does it: the row stays, marked deleted
  UPDATE public.posts SET is_deleted = true WHERE location_id = v_gone;
  -- Full marks and a busy place, set after the check-ins so nothing overwrites them
  UPDATE public.locations SET avg_rating = 5, total_checkins = 10 WHERE id IN (v_new, v_hidden);
  UPDATE public.locations SET avg_rating = 5, total_checkins = 9  WHERE id = v_gone;
  UPDATE public.locations SET avg_rating = 5, total_checkins = 10 WHERE id = v_visit;

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'ROLE', 'a', '',
    'A gets three picks',
      'SELECT count(*) = 3 FROM public.my_recommendations()', 'TRUE',
    'the best new place is offered',
      format(v_has, v_new), 'TRUE',
    'it matches A''s type and state',
      format('SELECT matches_type AND matches_state FROM public.my_recommendations() WHERE id = %L', v_new), 'TRUE',
    'a place A already visited is not offered',
      format(v_has, v_visit), 'FALSE',
    'a place whose only check-in was deleted counts as not visited',
      format(v_has, v_gone), 'TRUE',
    'a place that is not approved is never offered',
      format(v_has, v_hidden), 'FALSE',

    'ROLE', 'b', '',
    'a person with no history gets at most three picks',
      'SELECT count(*) <= 3 FROM public.my_recommendations()', 'TRUE',
    'and none of them is a place without check-ins',
      format(v_has, v_empty), 'FALSE',
    'places with check-ins can still be offered',
      format(v_has, v_new), 'TRUE',

    'ROLE', 'anon', '',
    'a signed-out visitor cannot call it',
      'SELECT * FROM public.my_recommendations()', 'permission denied'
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
      IF v_exp IN ('TRUE', 'FALSE') THEN
        EXECUTE v_sql INTO v_bool;
        IF v_bool IS NOT DISTINCT FROM (v_exp = 'TRUE') THEN
          v_pass := v_pass + 1;  res := res || E'\nPASS: ' || v_label;
        ELSE
          v_bad := v_bad + 1;    res := res || E'\nFAIL (check was not ' || lower(v_exp) || '): ' || v_label;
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
      IF v_exp NOT IN ('', 'TRUE', 'FALSE') AND SQLERRM LIKE '%' || v_exp || '%' THEN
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
