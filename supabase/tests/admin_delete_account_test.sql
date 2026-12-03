-- ============================================================
--  WHEELN — Test for 20261209000000_admin_delete_account.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved: it only ever
--  deletes the pretend accounts it makes itself.
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();
  v_orphan uuid := gen_random_uuid();  -- a login with no profile
  v_loc    uuid := gen_random_uuid();
  v_del    text := 'SELECT public.admin_delete_account(%L, %L)';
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
    (v_a_auth, 'zz-adm-a@example.invalid'),
    (v_b_auth, 'zz-adm-b@example.invalid'),
    (v_orphan, 'zz-adm-orphan@example.invalid');
  INSERT INTO public.users (id, auth_id, email, username, display_name) VALUES
    (v_a, v_a_auth, 'zz-adm-a@example.invalid', 'zz_adm_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-adm-b@example.invalid', 'zz_adm_b', 'Zz B');
  INSERT INTO public.locations (id, name, type, state, latitude, longitude, admin_approved)
    VALUES (v_loc, 'Zz Admin Park', 'off_road_park', 'TN', 36, -84, true);
  INSERT INTO public.posts (user_id, location_id, photo_url, star_rating, difficulty_rating) VALUES
    (v_a, v_loc, 'https://example.invalid/a.jpg', 5, 5),
    (v_b, v_loc, 'https://example.invalid/b.jpg', 3, 1);

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'ROLE', 'anon', '',
    'a signed-out visitor cannot look accounts up',
      $q$SELECT count(*) FROM public.admin_find_account('zz-adm-a@example.invalid')$q$, 'permission denied',

    'ROLE', 'b', '',
    'a signed-in person cannot look accounts up',
      $q$SELECT count(*) FROM public.admin_find_account('zz-adm-a@example.invalid')$q$, 'permission denied',
    'or delete someone else',
      format(v_del, 'zz-adm-a@example.invalid', 'zz_adm_a'), 'permission denied',
    'or use the shared removal steps',
      format('SELECT public.remove_account(%L, %L)', v_a_auth, v_a), 'permission denied',

    'ROLE', 'admin', '',
    'the look-up finds A, whatever the capitals',
      format($q$SELECT username = 'zz_adm_a' AND check_ins = 1 AND photo_folder = %L
                FROM public.admin_find_account('ZZ-Adm-A@example.invalid')$q$, v_a_auth), 'TRUE',
    'a wrong username deletes nothing',
      format(v_del, 'zz-adm-a@example.invalid', 'zz_adm_b'), 'does not match',
    'a missing username deletes nothing',
      format(v_del, 'zz-adm-a@example.invalid', NULL), 'does not match',
    'an unknown email deletes nothing',
      format(v_del, 'zz-nobody@example.invalid', 'zz_adm_a'), 'Found 0',
    'A is still there',
      format('SELECT count(*) = 1 FROM public.users WHERE id = %L', v_a), 'TRUE',
    'the owner can delete A',
      format(v_del, 'zz-adm-a@example.invalid', 'zz_adm_a'), '',
    'A''s login, profile and check-in are gone',
      format('SELECT (SELECT count(*) FROM auth.users WHERE id = %L) = 0
                 AND (SELECT count(*) FROM public.users WHERE id = %L) = 0
                 AND (SELECT count(*) FROM public.posts WHERE user_id = %L) = 0', v_a_auth, v_a, v_a), 'TRUE',
    'the place numbers were corrected',
      format('SELECT total_checkins = 1 AND avg_rating = 3 FROM public.locations WHERE id = %L', v_loc), 'TRUE',
    'B is untouched',
      format('SELECT count(*) = 1 FROM public.users WHERE id = %L', v_b), 'TRUE',
    'a login with no profile can be deleted',
      format(v_del, 'zz-adm-orphan@example.invalid', NULL), '',
    'and it is gone',
      format('SELECT count(*) = 0 FROM auth.users WHERE id = %L', v_orphan), 'TRUE'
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
