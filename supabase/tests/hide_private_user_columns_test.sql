-- ============================================================
--  WHEELN — Test for 20261121000000_hide_private_user_columns.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved.
-- ============================================================

DO $$
DECLARE
  v_me    uuid := gen_random_uuid();  v_auth  uuid := gen_random_uuid();
  v_other uuid := gen_random_uuid();
  v_new   uuid := gen_random_uuid();  -- a login that is about to create a profile
  v_place uuid := gen_random_uuid();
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
    (v_me,    v_auth,            'zz-priv-me@example.invalid',    'zz_priv_me',    'Zz Me'),
    (v_other, gen_random_uuid(), 'zz-priv-other@example.invalid', 'zz_priv_other', 'Zz Other');
  INSERT INTO public.locations (id, name, type, state, admin_approved)
    VALUES (v_place, 'Zz Privacy Park', 'off_road_park', 'TN', true);
  INSERT INTO public.events (organizer_email, event_name, event_date, package_type) VALUES
    ('zz-priv-me@example.invalid',    'zz-priv-mine',   current_date, (enum_range(NULL::package_type_enum))[1]),
    ('zz-priv-other@example.invalid', 'zz-priv-theirs', current_date, (enum_range(NULL::package_type_enum))[1]);

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'ROLE', 'me', '',
    'I can read other people''s public profile',
      format($q$SELECT count(*) = 1 FROM (SELECT username, display_name, avatar_url, badge_count
                FROM public.users WHERE id = %L) s$q$, v_other), 'TRUE',
    'I cannot read emails',
      'SELECT email FROM public.users', 'permission denied',
    'I cannot read my own email from the table either',
      format('SELECT email FROM public.users WHERE id = %L', v_me), 'permission denied',
    'I cannot read subscription status',
      'SELECT subscription_status FROM public.users', 'permission denied',
    'I cannot read payment ids',
      'SELECT revenuecat_user_id FROM public.users', 'permission denied',
    'I cannot read who is suspended',
      'SELECT is_suspended FROM public.users', 'permission denied',
    'I cannot read everything at once',
      'SELECT * FROM public.users', 'permission denied',
    'I cannot search by email',
      $q$SELECT id FROM public.users WHERE email = 'zz-priv-other@example.invalid'$q$, 'permission denied',
    'I can still add a trail',
      format($q$INSERT INTO public.courses (location_id, name) VALUES (%L, 'Zz Privacy Trail')$q$, v_place), '',
    'I can still edit my display name',
      format($q$UPDATE public.users SET display_name = 'Zz Me 2' WHERE id = %L$q$, v_me), '',
    'I see my own event',
      $q$SELECT count(*) = 1 FROM public.events WHERE event_name = 'zz-priv-mine'$q$, 'TRUE',
    'I do not see someone else''s event',
      $q$SELECT count(*) = 0 FROM public.events WHERE event_name = 'zz-priv-theirs'$q$, 'TRUE',
    'reading orders does not error',
      'SELECT count(*) >= 0 FROM public.organizer_orders', 'TRUE',

    'ROLE', 'new', '',
    'a new sign-up that claims someone else''s email still saves',
      format($q$INSERT INTO public.users (auth_id, email, username, display_name)
                VALUES (%L, 'zz-priv-other-claimed@example.invalid', 'zz_priv_new', 'Zz New')$q$, v_new), '',
    'ROLE', 'admin', '',
    'but the saved email is the login''s own',
      $q$SELECT email = 'zz-priv-new@example.invalid' FROM public.users WHERE username = 'zz_priv_new'$q$, 'TRUE',

    'ROLE', 'suspend', '',
    'ROLE', 'me', '',
    'a suspended person cannot add a trail',
      format($q$INSERT INTO public.courses (location_id, name) VALUES (%L, 'Zz Privacy Trail 2')$q$, v_place), 'cannot add',

    'ROLE', 'anon', '',
    'signed-out visitors cannot read users',
      'SELECT username FROM public.users', 'permission denied'
  ];

  FOR i IN 0 .. (array_length(steps, 1) / 3 - 1) LOOP
    v_label := steps[i * 3 + 1];
    v_sql   := steps[i * 3 + 2];
    v_exp   := steps[i * 3 + 3];

    IF v_label = 'ROLE' THEN
      RESET ROLE;
      IF v_sql = 'me' THEN
        PERFORM set_config('request.jwt.claims', json_build_object(
          'sub', v_auth, 'role', 'authenticated', 'email', 'zz-priv-me@example.invalid')::text, true);
        SET LOCAL ROLE authenticated;
      ELSIF v_sql = 'new' THEN
        PERFORM set_config('request.jwt.claims', json_build_object(
          'sub', v_new, 'role', 'authenticated', 'email', 'zz-priv-new@example.invalid')::text, true);
        SET LOCAL ROLE authenticated;
      ELSIF v_sql = 'anon' THEN
        PERFORM set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
        SET LOCAL ROLE anon;
      ELSIF v_sql = 'suspend' THEN
        UPDATE public.users SET is_suspended = true WHERE id = v_me;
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
