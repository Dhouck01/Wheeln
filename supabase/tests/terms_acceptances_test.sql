-- ============================================================
--  WHEELN — Test for 20261207000000_terms_acceptances.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved.
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();
  v_add    text := 'INSERT INTO public.terms_acceptances (user_id, version, accepted_at) VALUES (%L, %L, %L)';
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
    (v_a, v_a_auth, 'zz-terms-a@example.invalid', 'zz_terms_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-terms-b@example.invalid', 'zz_terms_b', 'Zz B');

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'ROLE', 'anon', '',
    'a signed-out visitor cannot agree for anyone',
      format(v_add, v_a, 'zz-1', '2000-01-01'), 'row-level security',

    'ROLE', 'a', '',
    'A can record their own agreement',
      format(v_add, v_a, 'zz-1', '2000-01-01'), '',
    'the date is the real one, not the one sent',
      $q$SELECT accepted_at > now() - interval '1 minute' FROM public.terms_acceptances WHERE version = 'zz-1'$q$, 'TRUE',
    'A cannot record it twice',
      format(v_add, v_a, 'zz-1', '2000-01-01'), 'duplicate key',
    'A cannot agree in B''s name',
      format(v_add, v_b, 'zz-1', '2000-01-01'), 'row-level security',
    'A cannot change it (nothing happens)',
      $q$UPDATE public.terms_acceptances SET version = 'zz-2'$q$, '',
    'A cannot delete it (nothing happens)',
      'DELETE FROM public.terms_acceptances', '',
    'it is still there unchanged',
      $q$SELECT count(*) = 1 FROM public.terms_acceptances WHERE version = 'zz-1'$q$, 'TRUE',

    'ROLE', 'b', '',
    'B cannot see A''s agreement',
      'SELECT count(*) = 0 FROM public.terms_acceptances', 'TRUE',

    'ROLE', 'admin', '',
    'deleting the profile removes the record',
      format('DELETE FROM public.users WHERE id = %L', v_a), '',
    'and it is gone',
      format('SELECT count(*) = 0 FROM public.terms_acceptances WHERE user_id = %L', v_a), 'TRUE'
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
