-- ============================================================
--  WHEELN — Test for 20261203000000_delete_own_checkin.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved.
--
--  The photo rule is only checked for being there. Removing a real file is
--  checked on the phone.
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();
  v_loc    uuid := gen_random_uuid();
  v_course uuid := gen_random_uuid();
  v_p1     uuid := gen_random_uuid();  -- A's check-in, with a trail
  v_p2     uuid := gen_random_uuid();  -- A's second check-in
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
    (v_a, v_a_auth, 'zz-del-a@example.invalid', 'zz_del_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-del-b@example.invalid', 'zz_del_b', 'Zz B');
  INSERT INTO public.locations (id, name, type, state, latitude, longitude, admin_approved) VALUES
    (v_loc, 'Zz Delete Park', 'off_road_park', 'TN', 36, -84, true);
  INSERT INTO public.courses (id, location_id, name, status) VALUES
    (v_course, v_loc, 'Zz Delete Trail', 'approved');
  INSERT INTO public.posts (id, user_id, location_id, photo_url, star_rating, difficulty_rating) VALUES
    (v_p1, v_a, v_loc, 'https://example.invalid/one.jpg', 5, 5),
    (v_p2, v_a, v_loc, 'https://example.invalid/two.jpg', 3, 1);
  INSERT INTO public.post_courses (post_id, course_id, star_rating, difficulty_rating) VALUES
    (v_p1, v_course, 4, 4);

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'before: the place has 2 check-ins and the trail has 1',
      format('SELECT (SELECT total_checkins = 2 FROM public.locations WHERE id = %L)
                 AND (SELECT total_checkins = 1 FROM public.courses WHERE id = %L)', v_loc, v_course), 'TRUE',

    'ROLE', 'anon', '',
    'a signed-out visitor cannot delete',
      format('SELECT public.delete_my_post(%L)', v_p1), 'permission denied',

    'ROLE', 'b', '',
    'someone else cannot delete A''s check-in',
      format('SELECT public.delete_my_post(%L)', v_p1), 'not yours',

    'ROLE', 'a', '',
    'A still cannot remove the row outright (nothing happens)',
      format('DELETE FROM public.posts WHERE id = %L', v_p1), '',
    'A can delete their own check-in and gets the photo address back',
      format($q$SELECT public.delete_my_post(%L) = 'https://example.invalid/one.jpg'$q$, v_p1), 'TRUE',
    'it is hidden from A',
      format('SELECT count(*) = 0 FROM public.posts WHERE id = %L', v_p1), 'TRUE',
    'deleting it twice is refused',
      format('SELECT public.delete_my_post(%L)', v_p1), 'not found',

    'ROLE', 'admin', '',
    'the record is kept, marked deleted',
      format('SELECT is_deleted FROM public.posts WHERE id = %L', v_p1), 'TRUE',
    'the place now has 1 check-in, rated 3 stars and 1 difficulty',
      format('SELECT total_checkins = 1 AND avg_rating = 3 AND avg_difficulty = 1
                FROM public.locations WHERE id = %L', v_loc), 'TRUE',
    'A''s check-in count is 1',
      format('SELECT total_checkins = 1 FROM public.users WHERE id = %L', v_a), 'TRUE',
    'the trail has no rides left',
      format('SELECT total_checkins = 0 AND avg_rating = 0 FROM public.courses WHERE id = %L', v_course), 'TRUE',
    'the other check-in is untouched',
      format('SELECT NOT is_deleted FROM public.posts WHERE id = %L', v_p2), 'TRUE',
    'the photo delete rule is in place',
      $q$SELECT count(*) = 1 FROM pg_policies WHERE schemaname = 'storage' AND tablename = 'objects'
           AND policyname = 'post-photos: owner delete' AND cmd = 'DELETE'$q$, 'TRUE'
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
