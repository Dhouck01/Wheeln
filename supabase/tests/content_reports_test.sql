-- ============================================================
--  WHEELN — Test for 20261204000000_content_reports.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved.
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();  -- reporter
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();  -- author
  v_loc    uuid := gen_random_uuid();
  v_post   uuid := gen_random_uuid();  -- B's check-in
  v_mine   uuid := gen_random_uuid();  -- A's check-in
  v_com    uuid := gen_random_uuid();  -- B's comment on A's check-in
  v_report text := 'INSERT INTO public.content_reports (reporter_user_id, post_id, comment_id, reason) VALUES (%L, %L, %L, %L)';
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
    (v_a, v_a_auth, 'zz-rep-a@example.invalid', 'zz_rep_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-rep-b@example.invalid', 'zz_rep_b', 'Zz B');
  INSERT INTO public.locations (id, name, type, state, latitude, longitude, admin_approved) VALUES
    (v_loc, 'Zz Report Park', 'off_road_park', 'TN', 36, -84, true);
  INSERT INTO public.posts (id, user_id, location_id, photo_url, star_rating, difficulty_rating) VALUES
    (v_post, v_b, v_loc, 'https://example.invalid/b.jpg', 4, 4),
    (v_mine, v_a, v_loc, 'https://example.invalid/a.jpg', 4, 4);
  INSERT INTO public.comments (id, user_id, post_id, message) VALUES (v_com, v_b, v_mine, 'zz comment');

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'ROLE', 'anon', '',
    'a signed-out visitor cannot report',
      format(v_report, v_a, v_post, NULL, 'spam'), 'row-level security',

    'ROLE', 'a', '',
    'A cannot report their own check-in',
      format(v_report, v_a, v_mine, NULL, 'spam'), 'row-level security',
    'A cannot report in someone else''s name',
      format(v_report, v_b, v_post, NULL, 'spam'), 'row-level security',
    'a made-up reason is refused',
      format(v_report, v_a, v_post, NULL, 'boring'), 'check constraint',
    'one report cannot cover a post and a comment',
      format(v_report, v_a, v_post, v_com, 'spam'), 'check constraint',
    'A can report B''s check-in',
      format(v_report, v_a, v_post, NULL, 'offensive'), '',
    'it is now hidden from A',
      format('SELECT count(*) = 0 FROM public.posts WHERE id = %L', v_post), 'TRUE',
    'A''s own check-in still shows',
      format('SELECT count(*) = 1 FROM public.posts WHERE id = %L', v_mine), 'TRUE',
    'A can report B''s comment',
      format(v_report, v_a, NULL, v_com, 'spam'), '',
    'the comment is now hidden from A',
      format('SELECT count(*) = 0 FROM public.comments WHERE id = %L', v_com), 'TRUE',
    'A sees their two reports',
      'SELECT count(*) = 2 FROM public.content_reports', 'TRUE',
    'A cannot close a report (nothing happens)',
      'UPDATE public.content_reports SET resolved_at = now()', '',
    'A cannot delete a report (nothing happens)',
      'DELETE FROM public.content_reports', '',
    'both reports are still there and open',
      'SELECT count(*) = 2 FROM public.content_reports WHERE resolved_at IS NULL', 'TRUE',

    'ROLE', 'b', '',
    'B still sees the reported check-in',
      format('SELECT count(*) = 1 FROM public.posts WHERE id = %L', v_post), 'TRUE',
    'B still sees the reported comment',
      format('SELECT count(*) = 1 FROM public.comments WHERE id = %L', v_com), 'TRUE',
    'B cannot see who reported them',
      'SELECT count(*) = 0 FROM public.content_reports', 'TRUE',

    'ROLE', 'admin', '',
    'suspend B',
      format('UPDATE public.users SET is_suspended = true WHERE id = %L', v_b), '',

    'ROLE', 'b', '',
    'a suspended person cannot check in',
      format($q$SELECT public.create_checkin(%L::uuid, 'https://example.invalid/c.jpg', NULL, 4, 4, '[]'::jsonb)$q$, v_loc), 'suspended',
    'a suspended person cannot comment',
      format($q$INSERT INTO public.comments (user_id, post_id, message) VALUES (%L, %L, 'no')$q$, v_b, v_mine), 'suspended',

    'ROLE', 'a', '',
    'someone not suspended can still check in',
      format($q$SELECT public.create_checkin(%L::uuid, 'https://example.invalid/d.jpg', NULL, 4, 4, '[]'::jsonb)$q$, v_loc), '',
    'and can still comment',
      format($q$INSERT INTO public.comments (user_id, post_id, message) VALUES (%L, %L, 'yes')$q$, v_a, v_mine), ''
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
