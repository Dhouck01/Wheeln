-- ============================================================
--  WHEELN — Test for 20261208000000_blocked_words.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends
--  with a red "error" on purpose: the message is the report. Every line
--  should start with PASS. Nothing the test does is saved. It uses a
--  made-up blocked word, "zzbadword".
-- ============================================================

DO $$
DECLARE
  v_a      uuid := gen_random_uuid();  v_a_auth uuid := gen_random_uuid();
  v_b      uuid := gen_random_uuid();  v_b_auth uuid := gen_random_uuid();
  v_loc    uuid := gen_random_uuid();
  v_post   uuid := gen_random_uuid();
  v_in     text := $q$SELECT public.create_checkin(%L::uuid, 'https://example.invalid/w.jpg', %L, 4, 4, '[]'::jsonb)$q$;
  v_say    text := 'INSERT INTO public.comments (user_id, post_id, message) VALUES (%L, %L, %L)';
  v_status text := 'SELECT public.username_status(%L) = %L';
  v_no     text := 'not allowed';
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
  INSERT INTO public.blocked_words (word) VALUES ('zzbadword') ON CONFLICT DO NOTHING;
  INSERT INTO public.users (id, auth_id, email, username, display_name) VALUES
    (v_a, v_a_auth, 'zz-word-a@example.invalid', 'zz_word_a', 'Zz A'),
    (v_b, v_b_auth, 'zz-word-b@example.invalid', 'zz_word_b', 'Zz zzbadword');
  INSERT INTO public.locations (id, name, type, state, latitude, longitude, admin_approved) VALUES
    (v_loc, 'Zz Word Park', 'off_road_park', 'TN', 36, -84, true);
  INSERT INTO public.posts (id, user_id, location_id, photo_url, star_rating, difficulty_rating) VALUES
    (v_post, v_a, v_loc, 'https://example.invalid/p.jpg', 4, 4);

  -- label, sql, expect: '' = must work, 'TRUE' = must be true, else = error must contain it
  steps := ARRAY[
    'ROLE', 'anon', '',
    'before signing in: a free username is ok',
      format(v_status, 'zz_word_new', 'ok'), 'TRUE',
    'a taken username is reported',
      format(v_status, 'zz_word_a', 'taken'), 'TRUE',
    'a username with a blocked word between underscores is reported',
      format(v_status, 'the_zzbadword_1', 'blocked'), 'TRUE',
    'a username with spaces is invalid',
      format(v_status, 'two words', 'invalid'), 'TRUE',
    'the word list cannot be read',
      'SELECT count(*) = 0 FROM public.blocked_words', 'TRUE',

    'ROLE', 'a', '',
    'a clean check-in message saves',
      format(v_in, v_loc, 'great day'), '',
    'a blocked word in a check-in is refused',
      format(v_in, v_loc, 'what a ZZBadWord, honestly'), v_no,
    'its plural is refused',
      format(v_in, v_loc, 'zzbadwords everywhere'), v_no,
    'a longer word that only contains it is allowed',
      format(v_in, v_loc, 'azzbadwordy'), '',
    'a blocked comment is refused',
      format(v_say, v_a, v_post, 'zzbadword!'), v_no,
    'a clean comment saves',
      format(v_say, v_a, v_post, 'nice'), '',
    'a blocked display name is refused',
      format($q$UPDATE public.users SET display_name = 'zzbadword' WHERE id = %L$q$, v_a), v_no,
    'a blocked bio is refused',
      format($q$UPDATE public.users SET bio = 'I am a zzbadword' WHERE id = %L$q$, v_a), v_no,
    'a clean bio saves',
      format($q$UPDATE public.users SET bio = 'I ride' WHERE id = %L$q$, v_a), '',
    'a blocked trail name is refused',
      format($q$INSERT INTO public.courses (location_id, name) VALUES (%L, 'Zzbadword Hill')$q$, v_loc), v_no,
    'A cannot add to the word list',
      $q$INSERT INTO public.blocked_words (word) VALUES ('zzother')$q$, 'row-level security',

    'ROLE', 'b', '',
    'someone with an old blocked name can still edit other things',
      format($q$UPDATE public.users SET bio = 'hello' WHERE id = %L$q$, v_b), ''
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
