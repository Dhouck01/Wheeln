-- ============================================================
--  WHEELN — Test for 20261205000000_user_blocks.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved.
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();  -- blocks B
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();  -- gets blocked
  v_c      uuid := gen_random_uuid();  v_c_auth uuid := gen_random_uuid();  -- bystander
  v_loc    uuid := gen_random_uuid();
  v_pa     uuid := gen_random_uuid();
  v_pb     uuid := gen_random_uuid();
  v_pc     uuid := gen_random_uuid();
  v_block  text := 'INSERT INTO public.user_blocks (blocker_user_id, blocked_user_id) VALUES (%L, %L)';
  v_like   text := 'INSERT INTO public.likes (user_id, post_id) VALUES (%L, %L)';
  v_say    text := 'INSERT INTO public.comments (user_id, post_id, message) VALUES (%L, %L, ''zz'')';
  v_ask    text := 'INSERT INTO public.friends (requester_id, addressee_id) VALUES (%L, %L)';
  v_sees   text := 'SELECT count(*) = %s FROM public.posts WHERE id = %L';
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
    (v_a, v_a_auth, 'zz-blk-a@example.invalid', 'zz_blk_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-blk-b@example.invalid', 'zz_blk_b', 'Zz B'),
    (v_c, v_c_auth, 'zz-blk-c@example.invalid', 'zz_blk_c', 'Zz C');
  INSERT INTO public.locations (id, name, type, state, latitude, longitude, admin_approved) VALUES
    (v_loc, 'Zz Block Park', 'off_road_park', 'TN', 36, -84, true);
  INSERT INTO public.posts (id, user_id, location_id, photo_url, star_rating, difficulty_rating) VALUES
    (v_pa, v_a, v_loc, 'https://example.invalid/a.jpg', 4, 4),
    (v_pb, v_b, v_loc, 'https://example.invalid/b.jpg', 4, 4),
    (v_pc, v_c, v_loc, 'https://example.invalid/c.jpg', 4, 4);
  INSERT INTO public.comments (user_id, post_id, message) VALUES
    (v_a, v_pc, 'from a'), (v_b, v_pc, 'from b');
  INSERT INTO public.friends (requester_id, addressee_id, status) VALUES (v_b, v_a, 'accepted');

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'the old v_feed view is gone',
      $q$SELECT to_regclass('public.v_feed') IS NULL$q$, 'TRUE',

    'ROLE', 'anon', '',
    'a signed-out visitor sees no check-ins',
      'SELECT count(*) = 0 FROM public.posts', 'TRUE',
    'a signed-out visitor sees no comments',
      'SELECT count(*) = 0 FROM public.comments', 'TRUE',

    'ROLE', 'a', '',
    'before blocking, A sees B''s check-in',
      format(v_sees, 1, v_pb), 'TRUE',
    'A cannot block in someone else''s name',
      format(v_block, v_c, v_b), 'row-level security',
    'A cannot block themselves',
      format(v_block, v_a, v_a), 'check constraint',
    'A can block B',
      format(v_block, v_a, v_b), '',
    'the friendship is gone',
      format('SELECT count(*) = 0 FROM public.friends WHERE requester_id = %L', v_b), 'TRUE',
    'A no longer sees B''s check-in',
      format(v_sees, 0, v_pb), 'TRUE',
    'A no longer sees B''s comment on C''s check-in',
      format('SELECT count(*) = 1 FROM public.comments WHERE post_id = %L', v_pc), 'TRUE',
    'A still sees C''s check-in',
      format(v_sees, 1, v_pc), 'TRUE',
    'A cannot like B''s check-in',
      format(v_like, v_a, v_pb), 'row-level security',
    'A cannot comment on B''s check-in',
      format(v_say, v_a, v_pb), 'row-level security',
    'A cannot send B a friend request',
      format(v_ask, v_a, v_b), 'row-level security',

    'ROLE', 'b', '',
    'B no longer sees A''s check-in',
      format(v_sees, 0, v_pa), 'TRUE',
    'B no longer sees A''s comment',
      format('SELECT count(*) = 1 FROM public.comments WHERE post_id = %L', v_pc), 'TRUE',
    'B cannot like A''s check-in',
      format(v_like, v_b, v_pa), 'row-level security',
    'B cannot comment on A''s check-in',
      format(v_say, v_b, v_pa), 'row-level security',
    'B cannot send A a friend request',
      format(v_ask, v_b, v_a), 'row-level security',
    'B cannot see that they were blocked',
      'SELECT count(*) = 0 FROM public.user_blocks', 'TRUE',
    'B cannot remove the block (nothing happens)',
      'DELETE FROM public.user_blocks', '',

    'ROLE', 'c', '',
    'C still sees both of them',
      format('SELECT count(*) = 2 FROM public.posts WHERE id IN (%L, %L)', v_pa, v_pb), 'TRUE',
    'C can like B''s check-in',
      format(v_like, v_c, v_pb), '',

    'ROLE', 'a', '',
    'the block is still there',
      'SELECT count(*) = 1 FROM public.user_blocks', 'TRUE',
    'A can unblock B',
      format('DELETE FROM public.user_blocks WHERE blocked_user_id = %L', v_b), '',
    'A sees B''s check-in again',
      format(v_sees, 1, v_pb), 'TRUE',
    'A can like it again',
      format(v_like, v_a, v_pb), ''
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
      ELSIF v_sql IN ('a', 'b', 'c') THEN
        PERFORM set_config('request.jwt.claims', json_build_object(
          'sub', CASE v_sql WHEN 'a' THEN v_a_auth WHEN 'b' THEN v_b_auth ELSE v_c_auth END,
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
