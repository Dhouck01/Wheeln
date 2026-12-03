-- ============================================================
--  WHEELN — Test for 20261206000000_delete_my_account.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved: it only ever
--  deletes the two pretend accounts it makes itself.
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();  -- leaves
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();  -- stays
  v_loc    uuid := gen_random_uuid();
  v_course uuid := gen_random_uuid();
  v_added  uuid := gen_random_uuid();  -- a trail A added
  v_pa     uuid := gen_random_uuid();
  v_pb     uuid := gen_random_uuid();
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
  INSERT INTO auth.users (id, email) VALUES
    (v_a_auth, 'zz-acc-a@example.invalid'),
    (v_b_auth, 'zz-acc-b@example.invalid');
  INSERT INTO public.users (id, auth_id, email, username, display_name) VALUES
    (v_a, v_a_auth, 'zz-acc-a@example.invalid', 'zz_acc_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-acc-b@example.invalid', 'zz_acc_b', 'Zz B');
  INSERT INTO public.locations (id, name, type, state, latitude, longitude, admin_approved, submitted_by_user_id)
    VALUES (v_loc, 'Zz Account Park', 'off_road_park', 'TN', 36, -84, true, v_a);
  INSERT INTO public.courses (id, location_id, name, status, created_by_user_id) VALUES
    (v_course, v_loc, 'Zz Account Trail', 'approved', NULL),
    (v_added,  v_loc, 'Zz Added By A',    'approved', v_a);
  INSERT INTO public.posts (id, user_id, location_id, photo_url, star_rating, difficulty_rating) VALUES
    (v_pa, v_a, v_loc, 'https://example.invalid/a.jpg', 5, 5),
    (v_pb, v_b, v_loc, 'https://example.invalid/b.jpg', 3, 1);
  INSERT INTO public.post_courses (post_id, course_id, star_rating, difficulty_rating) VALUES
    (v_pa, v_course, 5, 5);
  INSERT INTO public.likes (user_id, post_id) VALUES (v_a, v_pb), (v_b, v_pa), (v_b, v_pb);
  INSERT INTO public.comments (user_id, post_id, message) VALUES
    (v_a, v_pb, 'from a'), (v_b, v_pb, 'from b'), (v_b, v_pa, 'on a');
  INSERT INTO public.friends (requester_id, addressee_id, status) VALUES (v_a, v_b, 'accepted');
  INSERT INTO public.user_blocks (blocker_user_id, blocked_user_id) VALUES (v_b, v_a);

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'before: B''s check-in has 2 likes and 2 comments',
      format('SELECT like_count = 2 AND comment_count = 2 FROM public.posts WHERE id = %L', v_pb), 'TRUE',

    'ROLE', 'anon', '',
    'a signed-out visitor cannot call it',
      'SELECT public.delete_my_account()', 'permission denied',

    'ROLE', 'a', '',
    'A can delete their account',
      'SELECT public.delete_my_account()', '',

    'ROLE', 'admin', '',
    'A''s login is gone',
      format('SELECT count(*) = 0 FROM auth.users WHERE id = %L', v_a_auth), 'TRUE',
    'A''s profile is gone',
      format('SELECT count(*) = 0 FROM public.users WHERE id = %L', v_a), 'TRUE',
    'A''s check-in and its trail rating are gone',
      format('SELECT (SELECT count(*) FROM public.posts WHERE id = %L) = 0
                 AND (SELECT count(*) FROM public.post_courses WHERE post_id = %L) = 0', v_pa, v_pa), 'TRUE',
    'A''s comment is gone',
      format('SELECT count(*) = 1 FROM public.comments WHERE post_id = %L', v_pb), 'TRUE',
    'B''s check-in now shows 1 like and 1 comment',
      format('SELECT like_count = 1 AND comment_count = 1 FROM public.posts WHERE id = %L', v_pb), 'TRUE',
    'the place now has 1 check-in, rated 3 stars and 1 difficulty',
      format('SELECT total_checkins = 1 AND avg_rating = 3 AND avg_difficulty = 1
                FROM public.locations WHERE id = %L', v_loc), 'TRUE',
    'the trail has no rides left',
      format('SELECT total_checkins = 0 AND avg_rating = 0 FROM public.courses WHERE id = %L', v_course), 'TRUE',
    'the friendship and the block are gone',
      format('SELECT (SELECT count(*) FROM public.friends WHERE addressee_id = %L) = 0
                 AND (SELECT count(*) FROM public.user_blocks WHERE blocker_user_id = %L) = 0', v_b, v_b), 'TRUE',
    'the trail A added stays, without a name on it',
      format('SELECT created_by_user_id IS NULL FROM public.courses WHERE id = %L', v_added), 'TRUE',
    'the place A added stays, without a name on it',
      format('SELECT submitted_by_user_id IS NULL FROM public.locations WHERE id = %L', v_loc), 'TRUE',
    'B is untouched',
      format('SELECT total_checkins = 1 FROM public.users WHERE id = %L', v_b), 'TRUE',
    'B''s login is still there',
      format('SELECT count(*) = 1 FROM auth.users WHERE id = %L', v_b_auth), 'TRUE',
    'the email and username are free again',
      format($q$INSERT INTO public.users (auth_id, email, username, display_name)
                VALUES (%L, 'zz-acc-a@example.invalid', 'zz_acc_a', 'Zz A again')$q$, gen_random_uuid()), ''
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
