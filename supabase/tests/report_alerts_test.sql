-- ============================================================
--  WHEELN — Test for 20261210000000_report_alerts.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved, and no email is
--  sent (queued emails are undone with everything else).
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();  -- reporter
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();  -- author
  v_loc    uuid := gen_random_uuid();
  v_p1     uuid := gen_random_uuid();
  v_p2     uuid := gen_random_uuid();
  v_com    uuid := gen_random_uuid();
  v_report text := 'INSERT INTO public.content_reports (reporter_user_id, post_id, comment_id, reason, note) VALUES (%L, %L, %L, ''spam'', ''zz test'')';
  v_status text := 'SELECT count(*) = 1 FROM public.report_alerts a JOIN public.content_reports r ON r.id = a.report_id WHERE (r.post_id = %L OR r.comment_id = %L) AND a.status = ANY (%L)';
  v_sent   text;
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
  -- With a key saved an alert is queued; without one it is logged as 'no key'
  v_sent := CASE WHEN EXISTS (SELECT 1 FROM vault.decrypted_secrets WHERE name = 'resend_api_key')
                 THEN '{queued}' ELSE '{no key}' END;
  res := E'
(Resend key saved: ' || CASE WHEN v_sent = '{queued}' THEN 'yes)' ELSE 'NO)' END;

  INSERT INTO public.users (id, auth_id, email, username, display_name) VALUES
    (v_a, v_a_auth, 'zz-alert-a@example.invalid', 'zz_alert_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-alert-b@example.invalid', 'zz_alert_b', 'Zz B');
  INSERT INTO public.locations (id, name, type, state, latitude, longitude, admin_approved)
    VALUES (v_loc, 'Zz Alert Park', 'off_road_park', 'TN', 36, -84, true);
  INSERT INTO public.posts (id, user_id, location_id, photo_url, star_rating, difficulty_rating) VALUES
    (v_p1, v_b, v_loc, 'https://example.invalid/1.jpg', 4, 4),
    (v_p2, v_b, v_loc, 'https://example.invalid/2.jpg', 4, 4);
  INSERT INTO public.comments (id, user_id, post_id, message) VALUES (v_com, v_b, v_p1, 'zz comment');
  -- Start from a quiet hour, whatever really happened (undone afterwards)
  UPDATE public.report_alerts SET created_at = now() - interval '2 hours';

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'ROLE', 'a', '',
    'A can report a check-in',
      format(v_report, v_a, v_p1, NULL), '',
    'A can report a comment',
      format(v_report, v_a, NULL, v_com), '',
    'A cannot read the alert log',
      'SELECT count(*) = 0 FROM public.report_alerts', 'TRUE',
    'A cannot write to the alert log',
      format($q$INSERT INTO public.report_alerts (report_id, status) VALUES (%L, 'queued')$q$, gen_random_uuid()), 'row-level security',

    'ROLE', 'admin', '',
    'an alert was handled for the check-in report',
      format(v_status, v_p1, NULL, v_sent), 'TRUE',
    'and for the comment report',
      format(v_status, NULL, v_com, v_sent), 'TRUE',
    'fill the hour',
      $q$DO $x$
         DECLARE v_id uuid; v_user uuid;
         BEGIN
           FOR i IN 1..20 LOOP
             INSERT INTO public.users (auth_id, email, username, display_name)
               VALUES (gen_random_uuid(), 'zz-alert-n' || i || '@example.invalid', 'zz_alert_n' || i, 'Zz N')
               RETURNING id INTO v_user;
             INSERT INTO public.content_reports (reporter_user_id, post_id, reason)
               SELECT v_user, p.id, 'other' FROM public.posts p
                WHERE p.photo_url = 'https://example.invalid/1.jpg'
               RETURNING id INTO v_id;
             UPDATE public.report_alerts SET status = 'queued', created_at = now() WHERE report_id = v_id;
           END LOOP;
         END $x$ $q$, '',

    'ROLE', 'a', '',
    'A can still report when the hour is full',
      format(v_report, v_a, v_p2, NULL), '',

    'ROLE', 'admin', '',
    'that one was held back by the limit',
      format(v_status, v_p2, NULL, '{hourly limit}'), 'TRUE'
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
