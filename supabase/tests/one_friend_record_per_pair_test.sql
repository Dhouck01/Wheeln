-- ============================================================
--  WHEELN — Test for 20261202000000_one_friend_record_per_pair.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved.
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();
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
    (v_a, v_a_auth, 'zz-pair-a@example.invalid', 'zz_pair_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-pair-b@example.invalid', 'zz_pair_b', 'Zz B');

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'ROLE', 'a', '',
    'A can send B a request',
      format('INSERT INTO public.friends (requester_id, addressee_id) VALUES (%L, %L)', v_a, v_b), '',
    'A cannot send it twice',
      format('INSERT INTO public.friends (requester_id, addressee_id) VALUES (%L, %L)', v_a, v_b), 'duplicate key',
    'A cannot accept their own request (nothing changes)',
      format($q$UPDATE public.friends SET status = 'accepted' WHERE requester_id = %L$q$, v_a), '',
    'and it is still waiting',
      format($q$SELECT status = 'pending' FROM public.friends WHERE requester_id = %L$q$, v_a), 'TRUE',

    'ROLE', 'b', '',
    'B cannot send one back while A''s is there',
      format('INSERT INTO public.friends (requester_id, addressee_id) VALUES (%L, %L)', v_b, v_a), 'duplicate key',
    'B can decline by deleting it',
      format('DELETE FROM public.friends WHERE requester_id = %L', v_a), '',
    'after that B can send a request',
      format('INSERT INTO public.friends (requester_id, addressee_id) VALUES (%L, %L)', v_b, v_a), '',

    'ROLE', 'a', '',
    'A can accept it',
      format($q$UPDATE public.friends SET status = 'accepted' WHERE requester_id = %L$q$, v_b), '',
    'and it is accepted',
      format($q$SELECT status = 'accepted' FROM public.friends WHERE requester_id = %L$q$, v_b), 'TRUE',
    'there is exactly one record for the pair',
      format('SELECT count(*) = 1 FROM public.friends WHERE requester_id IN (%L, %L)', v_a, v_b), 'TRUE',
    'A can remove the friend',
      format('DELETE FROM public.friends WHERE requester_id = %L', v_b), '',
    'and the record is gone',
      format('SELECT count(*) = 0 FROM public.friends WHERE requester_id IN (%L, %L)', v_a, v_b), 'TRUE'
  ];

  FOR i IN 0 .. (array_length(steps, 1) / 3 - 1) LOOP
    v_label := steps[i * 3 + 1];
    v_sql   := steps[i * 3 + 2];
    v_exp   := steps[i * 3 + 3];

    IF v_label = 'ROLE' THEN
      RESET ROLE;
      PERFORM set_config('request.jwt.claims', json_build_object(
        'sub', CASE v_sql WHEN 'a' THEN v_a_auth ELSE v_b_auth END,
        'role', 'authenticated')::text, true);
      SET LOCAL ROLE authenticated;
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
