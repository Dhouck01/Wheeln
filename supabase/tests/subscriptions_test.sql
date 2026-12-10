-- ============================================================
--  WHEELN — Test for 20261214000000_subscriptions.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved.
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();
  -- a RevenueCat-style message: id, type, who, when (ms), period end (ms or null)
  v_ev     text := $q$SELECT public.apply_revenuecat_event(jsonb_build_object(
                      'id', %L, 'type', %L, 'app_user_id', %L,
                      'event_timestamp_ms', %s, 'expiration_at_ms', %s))$q$;
  v_t0     bigint := 1800000000000;   -- a fixed starting time in the future, in ms
  v_future bigint := 4000000000000;   -- far in the future
  v_past   bigint := 1000000000000;   -- long ago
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
    (v_a, v_a_auth, 'zz-sub-a@example.invalid', 'zz_sub_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-sub-b@example.invalid', 'zz_sub_b', 'Zz B');

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'ROLE', 'a', '',
    'a new person is free and not premium',
      $q$SELECT status = 'free' AND is_premium = false FROM public.my_subscription()$q$, 'TRUE',
    'A cannot give themselves a subscription',
      $q$UPDATE public.users SET subscription_status = 'active' WHERE username = 'zz_sub_a'$q$, 'cannot be changed',
    'A cannot call the RevenueCat function',
      format(v_ev, 'e0', 'INITIAL_PURCHASE', v_a_auth, v_t0, v_future), 'permission denied',
    'A cannot read the subscription tables',
      $q$SELECT (SELECT count(*) FROM public.user_subscriptions) = 0 AND (SELECT count(*) FROM public.subscription_events) = 0$q$, 'TRUE',
    'A cannot write to the subscription tables',
      format($q$INSERT INTO public.user_subscriptions (user_id, expires_at, last_event_at) VALUES (%L, now(), now())$q$, v_a), 'row-level security',

    'ROLE', 'anon', '',
    'signed-out visitors cannot ask',
      $q$SELECT * FROM public.my_subscription()$q$, 'permission denied',

    'ROLE', 'admin', '',
    'a purchase makes A active',
      format(v_ev, 'e1', 'INITIAL_PURCHASE', v_a_auth, v_t0, v_future), '',
    'the status is stored',
      $q$SELECT subscription_status = 'active' AND revenuecat_user_id IS NOT NULL FROM public.users WHERE username = 'zz_sub_a'$q$, 'TRUE',
    'the result says active',
      format(v_ev, 'e1b', 'RENEWAL', v_a_auth, v_t0 + 1000, v_future) || ' = ''active''', 'TRUE',

    'ROLE', 'a', '',
    'A is premium now',
      $q$SELECT status = 'active' AND is_premium FROM public.my_subscription()$q$, 'TRUE',
    'ROLE', 'b', '',
    'B is still free (and sees only their own status)',
      $q$SELECT count(*) = 1 AND bool_and(status = 'free' AND NOT is_premium) FROM public.my_subscription()$q$, 'TRUE',

    'ROLE', 'admin', '',
    'the same message again does nothing',
      format(v_ev, 'e1', 'EXPIRATION', v_a_auth, v_t0 + 5000, v_past) || ' = ''ignored: already handled''', 'TRUE',
    'a late older message is ignored',
      format(v_ev, 'e2', 'EXPIRATION', v_a_auth, v_t0 - 5000, v_past) || ' = ''ignored: older than the current status''', 'TRUE',
    'A is still active',
      $q$SELECT subscription_status = 'active' FROM public.users WHERE username = 'zz_sub_a'$q$, 'TRUE',
    'cancelling keeps a paid period going',
      format(v_ev, 'e3', 'CANCELLATION', v_a_auth, v_t0 + 10000, v_future) || ' = ''cancelled''', 'TRUE',
    'ROLE', 'a', '',
    'cancelled but not yet ended is still premium',
      $q$SELECT status = 'cancelled' AND is_premium FROM public.my_subscription()$q$, 'TRUE',

    'ROLE', 'admin', '',
    'a card problem is past_due',
      format(v_ev, 'e4', 'BILLING_ISSUE', v_a_auth, v_t0 + 20000, v_future) || ' = ''past_due''', 'TRUE',
    'cancelled with the period already over is not premium',
      format(v_ev, 'e5', 'CANCELLATION', v_a_auth, v_t0 + 30000, v_past) || ' = ''cancelled''', 'TRUE',
    'ROLE', 'a', '',
    'so A is not premium',
      $q$SELECT status = 'cancelled' AND NOT is_premium FROM public.my_subscription()$q$, 'TRUE',

    'ROLE', 'admin', '',
    'a new purchase makes A premium again',
      format(v_ev, 'e6', 'INITIAL_PURCHASE', v_a_auth, v_t0 + 40000, v_future) || ' = ''active''', 'TRUE',
    'expiry returns A to free',
      format(v_ev, 'e7', 'EXPIRATION', v_a_auth, v_t0 + 50000, v_past) || ' = ''free''', 'TRUE',
    'ROLE', 'a', '',
    'and A is not premium',
      $q$SELECT status = 'free' AND NOT is_premium FROM public.my_subscription()$q$, 'TRUE',

    'ROLE', 'admin', '',
    'a message for an unknown person is ignored',
      format(v_ev, 'e8', 'INITIAL_PURCHASE', gen_random_uuid(), v_t0 + 60000, v_future) || ' = ''ignored: unknown person''', 'TRUE',
    'an anonymous RevenueCat id is ignored',
      format(v_ev, 'e9', 'INITIAL_PURCHASE', '$RCAnonymousID:abc123', v_t0 + 60000, v_future) || ' = ''ignored: not a login id''', 'TRUE',
    'a message of a kind we do not use is ignored',
      format(v_ev, 'e10', 'TEST', v_a_auth, v_t0 + 70000, v_future) || ' = ''ignored: TEST''', 'TRUE',
    'an incomplete message is ignored, not an error',
      $q$SELECT public.apply_revenuecat_event('{"type": "RENEWAL"}'::jsonb) = 'ignored: incomplete message'$q$, 'TRUE',
    'the hand-made premium switch works',
      $q$UPDATE public.users SET subscription_status = 'active' WHERE username = 'zz_sub_b'$q$, '',
    'ROLE', 'b', '',
    'so B is premium (no end date means no end)',
      $q$SELECT status = 'active' AND is_premium FROM public.my_subscription()$q$, 'TRUE',

    'ROLE', 'admin', '',
    'deleting an account removes its subscription records',
      format($q$DELETE FROM public.users WHERE id = %L$q$, v_a), '',
    'they are gone',
      format($q$SELECT (SELECT count(*) FROM public.user_subscriptions WHERE user_id = %L) = 0
                 AND (SELECT count(*) FROM public.subscription_events WHERE user_id = %L) = 0$q$, v_a, v_a), 'TRUE'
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
