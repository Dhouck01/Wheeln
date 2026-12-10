-- ============================================================
--  WHEELN — Test for 20261215000000_one_checkin_per_place_per_day.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends with
--  an error on purpose: the message is the report (every line should start
--  with PASS) and the error makes the database undo everything the test did.
--  It makes its own test accounts and places.
-- ============================================================

DO $$
DECLARE
  v_tu1 uuid := gen_random_uuid();  v_auth1 uuid := gen_random_uuid();
  v_tu2 uuid := gen_random_uuid();  v_auth2 uuid := gen_random_uuid();
  v_l1  uuid := gen_random_uuid();
  v_l2  uuid := gen_random_uuid();
  v_call text := $q$SELECT public.create_checkin(%L::uuid, %L::text, %L::text, 4, 3, '[]'::jsonb)$q$;
  steps   text[];
  i       integer;
  v_label text;
  v_sql   text;
  v_exp   text;
  v_bool  boolean;
  v_pass  integer := 0;
  v_bad   integer := 0;
  res     text := '';
BEGIN
  INSERT INTO public.users (id, auth_id, email, username, display_name) VALUES
    (v_tu1, v_auth1, 'zz-day-1@example.invalid', 'zz_day_1', 'Zz Day 1'),
    (v_tu2, v_auth2, 'zz-day-2@example.invalid', 'zz_day_2', 'Zz Day 2');
  INSERT INTO public.locations (id, name, type, state, latitude, longitude, admin_approved) VALUES
    (v_l1, 'Zz Day Track',   'track', 'TN', 36, -84, true),
    (v_l2, 'Zz Day Track 2', 'track', 'KY', 37, -85, true);

  steps := ARRAY[
    'ROLE', 'u1', '',
    'before any check-in, checked_in_today is false',
      format($q$SELECT public.checked_in_today(%L) = false$q$, v_l1), 'TRUE',
    'the first check-in at a place today saves',
      format(v_call, v_l1, 'https://example.invalid/1.jpg', 'zz-day-1'), '',
    'checked_in_today is now true for that place',
      format($q$SELECT public.checked_in_today(%L)$q$, v_l1), 'TRUE',
    'and still false for a different place',
      format($q$SELECT public.checked_in_today(%L) = false$q$, v_l2), 'TRUE',
    'a second check-in at the same place today is refused with a readable message',
      format(v_call, v_l1, 'https://example.invalid/2.jpg', 'zz-day-2'), 'already checked in here today',
    'the refused one left no post behind',
      $q$SELECT count(*) = 1 FROM public.posts WHERE message LIKE 'zz-day-%'$q$, 'TRUE',
    'a different place the same day is fine',
      format(v_call, v_l2, 'https://example.invalid/3.jpg', 'zz-day-3'), '',

    'ROLE', 'u2', '',
    'another person can check in at the first place today',
      format(v_call, v_l1, 'https://example.invalid/4.jpg', 'zz-day-4'), '',
    'their checked_in_today is about their own check-ins only',
      format($q$SELECT public.checked_in_today(%L)$q$, v_l1), 'TRUE',

    'ROLE', 'admin', '',
    'delete the first person''s check-in the way delete_my_post does',
      $q$UPDATE public.posts SET is_deleted = true WHERE message = 'zz-day-1'$q$, '',
    'ROLE', 'u1', '',
    'after deleting it, checked_in_today is false again',
      format($q$SELECT public.checked_in_today(%L) = false$q$, v_l1), 'TRUE',
    'and a new check-in at that place works',
      format(v_call, v_l1, 'https://example.invalid/5.jpg', 'zz-day-5'), '',

    'ROLE', 'admin', '',
    'make that check-in two days old (an earlier day)',
      $q$UPDATE public.posts SET created_at = created_at - interval '2 days' WHERE message = 'zz-day-5'$q$, '',
    'ROLE', 'u1', '',
    'an older check-in does not count as today',
      format($q$SELECT public.checked_in_today(%L) = false$q$, v_l1), 'TRUE',
    'so checking in again at that place works',
      format(v_call, v_l1, 'https://example.invalid/6.jpg', 'zz-day-6'), '',

    'ROLE', 'anon', '',
    'a signed-out caller cannot ask checked_in_today',
      format($q$SELECT public.checked_in_today(%L)$q$, v_l1), 'permission denied',
    'a signed-out caller cannot check in',
      format(v_call, v_l1, 'https://example.invalid/7.jpg', 'zz-day-7'), 'permission denied'
  ];

  -- ---------- run the steps ----------
  FOR i IN 0 .. (array_length(steps, 1) / 3 - 1) LOOP
    v_label := steps[i * 3 + 1];
    v_sql   := steps[i * 3 + 2];
    v_exp   := steps[i * 3 + 3];

    IF v_label = 'ROLE' THEN
      RESET ROLE;
      IF v_sql = 'u1' THEN
        PERFORM set_config('request.jwt.claims',
          json_build_object('sub', v_auth1, 'role', 'authenticated')::text, true);
        SET LOCAL ROLE authenticated;
      ELSIF v_sql = 'u2' THEN
        PERFORM set_config('request.jwt.claims',
          json_build_object('sub', v_auth2, 'role', 'authenticated')::text, true);
        SET LOCAL ROLE authenticated;
      ELSIF v_sql = 'anon' THEN
        PERFORM set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
        SET LOCAL ROLE anon;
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

  -- Always end with an error so the database undoes everything above
  RAISE EXCEPTION E'TEST REPORT (this error is on purpose, nothing was saved). % passed, % need a look.%',
    v_pass, v_bad, res;
END;
$$;
