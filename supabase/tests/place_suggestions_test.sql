-- ============================================================
--  WHEELN — Test for 20261212000000_place_suggestions.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved, and no email is
--  sent (queued emails are undone with everything else).
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();
  v_loc    uuid := gen_random_uuid();  -- approved place
  v_hid    uuid := gen_random_uuid();  -- hidden place
  v_sug    text := 'SELECT public.suggest_place(%L, %L, %L, %L, %L, %L)';
  v_rep    text := 'INSERT INTO public.place_reports (location_id, reporter_user_id, reason, note) VALUES (%L, %L, %L, %L)';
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
  v_sent := CASE WHEN EXISTS (SELECT 1 FROM vault.decrypted_secrets WHERE name = 'resend_api_key')
                 THEN '{queued}' ELSE '{no key}' END;
  res := E'
(Resend key saved: ' || CASE WHEN v_sent = '{queued}' THEN 'yes)' ELSE 'NO)' END;

  INSERT INTO public.users (id, auth_id, email, username, display_name) VALUES
    (v_a, v_a_auth, 'zz-sug-a@example.invalid', 'zz_sug_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-sug-b@example.invalid', 'zz_sug_b', 'Zz B');
  INSERT INTO public.locations (id, name, type, state, latitude, longitude, admin_approved) VALUES
    (v_loc, 'Zz Existing Park', 'off_road_park', 'TN', 36, -84, true),
    (v_hid, 'Zz Hidden Park',   'off_road_park', 'TN', 36, -84, false);
  UPDATE public.place_alerts SET created_at = now() - interval '2 hours';
  INSERT INTO public.blocked_words (word) VALUES ('zzbadword') ON CONFLICT DO NOTHING;

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'ROLE', 'a', '',
    'A can suggest a place',
      format(v_sug, 'Zz New Raceway', 'track', 'tn', 'Knoxville', 'https://example.invalid', 'Great place'), '',
    'A cannot see it (hidden until approved)',
      $q$SELECT count(*) = 0 FROM public.locations WHERE name = 'Zz New Raceway'$q$, 'TRUE',
    'name too short',
      format(v_sug, 'ab', 'track', 'TN', NULL, NULL, NULL), 'needs 3 to 80',
    'no state',
      format(v_sug, 'Zz Another Track', 'track', '', NULL, NULL, NULL), 'Pick a state',
    'unknown type',
      format(v_sug, 'Zz Another Track', 'car_show', 'TN', NULL, NULL, NULL), 'kind of place',
    'website without http',
      format(v_sug, 'Zz Another Track', 'track', 'TN', NULL, 'example.invalid', NULL), 'must start with http',
    'note too long',
      format(v_sug, 'Zz Another Track', 'track', 'TN', NULL, NULL, repeat('x', 301)), '300 characters',
    'same name as an approved place',
      format(v_sug, 'zz existing park', 'off_road_park', 'TN', NULL, NULL, NULL), 'already on Wheeln',
    'same name as a hidden place',
      format(v_sug, 'Zz Hidden Park', 'off_road_park', 'TN', NULL, NULL, NULL), 'already on Wheeln',
    'same name in another state is fine',
      format(v_sug, 'Zz Existing Park', 'off_road_park', 'KY', NULL, NULL, NULL), '',
    'blocked word in the name',
      format(v_sug, 'Zz zzbadword Track', 'track', 'TN', NULL, NULL, NULL), 'not allowed',
    'blocked word in the note',
      format(v_sug, 'Zz Clean Track', 'track', 'TN', NULL, NULL, 'this is zzbadword'), 'not allowed',
    'A can suggest 3 more (5 in total)',
      $q$SELECT public.suggest_place('Zz Track 3', 'track', 'TN'), public.suggest_place('Zz Track 4', 'track', 'TN'), public.suggest_place('Zz Track 5', 'track', 'TN')$q$, '',
    'a sixth in a day is refused',
      format(v_sug, 'Zz Track 6', 'track', 'TN', NULL, NULL, NULL), 'up to 5 places',

    'ROLE', 'admin', '',
    'the suggestion is saved hidden, with A as the submitter and zero counters',
      $q$SELECT admin_approved = false AND total_checkins = 0 AND avg_rating = 0
                AND submitted_by_user_id = (SELECT id FROM public.users WHERE username = 'zz_sug_a')
                AND state = 'TN' AND city = 'Knoxville' AND description = 'Great place'
           FROM public.locations WHERE name = 'Zz New Raceway'$q$, 'TRUE',
    'an alert was handled for it',
      format($q$SELECT count(*) = 1 FROM public.place_alerts a JOIN public.locations l ON l.id = a.ref_id
                 WHERE a.kind = 'suggestion' AND l.name = 'Zz New Raceway' AND a.status = ANY (%L)$q$, v_sent), 'TRUE',
    'a place added in the SQL editor sends no alert',
      $q$WITH n AS (INSERT INTO public.locations (name, type, state, admin_approved)
                    VALUES ('Zz Seeded', 'track', 'TN', true) RETURNING id)
         SELECT NOT EXISTS (SELECT 1 FROM public.place_alerts a JOIN n ON n.id = a.ref_id)$q$, 'TRUE',

    'ROLE', 'b', '',
    'B cannot see A''s suggestion',
      $q$SELECT count(*) = 0 FROM public.locations WHERE name = 'Zz New Raceway'$q$, 'TRUE',

    'ROLE', 'anon', '',
    'signed-out visitors cannot suggest',
      format(v_sug, 'Zz Anon Track', 'track', 'TN', NULL, NULL, NULL), 'permission denied',

    'ROLE', 'admin', '',
    'suspend B',
      format($q$UPDATE public.users SET is_suspended = true WHERE id = %L$q$, v_b), '',
    'ROLE', 'b', '',
    'a suspended person cannot suggest',
      format(v_sug, 'Zz Suspended Track', 'track', 'TN', NULL, NULL, NULL), 'cannot suggest',
    'a suspended person cannot report a place',
      format(v_rep, v_loc, v_b, 'closed', NULL), 'cannot send reports',

    'ROLE', 'admin', '',
    'unsuspend B',
      format($q$UPDATE public.users SET is_suspended = false WHERE id = %L$q$, v_b), '',

    'ROLE', 'a', '',
    'A can report a place as closed',
      format(v_rep, v_loc, v_a, 'closed', 'Gate is chained shut'), '',
    'a second open report on the same place is refused',
      format(v_rep, v_loc, v_a, 'wrong_info', NULL), 'duplicate key',
    'A can read their own report',
      $q$SELECT count(*) = 1 FROM public.place_reports$q$, 'TRUE',
    'a hidden place cannot be reported',
      format(v_rep, v_hid, v_a, 'closed', NULL), 'row-level security',
    'cannot report as someone else',
      format(v_rep, v_loc, v_b, 'closed', NULL), 'row-level security',
    'an unknown reason is refused',
      format(v_rep, v_loc, v_a, 'rude', NULL), 'check constraint',
    'a long note is refused',
      format(v_rep, v_loc, v_a, 'other', repeat('x', 301)), 'check constraint',
    'A cannot change a report',
      $q$DO $x$ DECLARE n integer; BEGIN
           UPDATE public.place_reports SET resolved_at = now();
           GET DIAGNOSTICS n = ROW_COUNT;
           IF n > 0 THEN RAISE EXCEPTION 'was changed'; END IF;
         END $x$ $q$, '',

    'ROLE', 'b', '',
    'B cannot see A''s report',
      $q$SELECT count(*) = 0 FROM public.place_reports$q$, 'TRUE',
    'blocked word in a report note',
      format(v_rep, v_loc, v_b, 'other', 'zzbadword here'), 'not allowed',
    'B can report the same place',
      format(v_rep, v_loc, v_b, 'duplicate', NULL), '',

    'ROLE', 'admin', '',
    'an alert was handled for A''s report',
      format($q$SELECT count(*) = 1 FROM public.place_alerts a JOIN public.place_reports r ON r.id = a.ref_id
                 WHERE a.kind = 'report' AND r.reporter_user_id = %L AND a.status = ANY (%L)$q$, v_a, v_sent), 'TRUE',
    'close A''s report',
      format($q$UPDATE public.place_reports SET resolved_at = now() WHERE reporter_user_id = %L$q$, v_a), '',
    'ROLE', 'a', '',
    'A reports the same place again after it was closed',
      format(v_rep, v_loc, v_a, 'wrong_info', NULL), '',

    'ROLE', 'admin', '',
    'A has now sent 10 reports in a day',
      format($q$INSERT INTO public.place_reports (location_id, reporter_user_id, reason)
                SELECT l.id, %L, 'other' FROM public.locations l
                 WHERE l.admin_approved AND l.id <> %L LIMIT 8$q$, v_a, v_loc), '',
    'ROLE', 'a', '',
    'an eleventh report in a day is refused',
      format(v_rep, v_hid, v_a, 'other', NULL), 'up to 10 place reports',

    'ROLE', 'admin', '',
    'deleting an account removes its place reports',
      format($q$DELETE FROM public.users WHERE id = %L$q$, v_a), '',
    'they are gone',
      format($q$SELECT count(*) = 0 FROM public.place_reports WHERE reporter_user_id = %L$q$, v_a), 'TRUE'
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
