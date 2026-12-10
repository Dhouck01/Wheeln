-- ============================================================
--  WHEELN — Test for 20261216000000_event_checkin.sql and 20261217000000_event_checkin_post.sql
--
--  Paste the whole file into the Supabase SQL editor and run it. It ends with
--  an error on purpose: the message is the report (every line should start
--  with PASS) and the error makes the database undo everything the test did.
-- ============================================================

DO $$
DECLARE
  v_tu1 uuid := gen_random_uuid();  v_auth1 uuid := gen_random_uuid();
  v_tu2 uuid := gen_random_uuid();  v_auth2 uuid := gen_random_uuid();
  v_today date := (now() AT TIME ZONE 'America/New_York')::date;
  v_ok uuid; v_nobadge uuid; v_future uuid; v_past uuid; v_expired uuid; v_pending uuid; v_cancelled uuid;
  v_badge uuid;
  v_loc uuid := gen_random_uuid();
  v_call text := $q$SELECT public.checkin_to_event(%L::uuid)$q$;
  steps   text[];
  i       integer;
  v_label text; v_sql text; v_exp text; v_bool boolean;
  v_pass  integer := 0;
  v_bad   integer := 0;
  res     text := '';
BEGIN
  INSERT INTO public.users (id, auth_id, email, username, display_name) VALUES
    (v_tu1, v_auth1, 'zz-ev-1@example.invalid', 'zz_ev_1', 'Zz Ev 1'),
    (v_tu2, v_auth2, 'zz-ev-2@example.invalid', 'zz_ev_2', 'Zz Ev 2');

  INSERT INTO public.locations (id, name, type, state, latitude, longitude, admin_approved)
    VALUES (v_loc, 'Zz Ev Place', 'track', 'TN', 36, -84, true);
  INSERT INTO public.events (organizer_email, event_name, event_date, package_type, status)
    VALUES ('zz@example.invalid', 'Zz Ev OK', v_today, 'starter', 'active') RETURNING id INTO v_ok;
  INSERT INTO public.events (organizer_email, event_name, event_date, package_type, status)
    VALUES ('zz@example.invalid', 'Zz Ev No Badge', v_today - 1, 'starter', 'active') RETURNING id INTO v_nobadge;
  INSERT INTO public.events (organizer_email, event_name, event_date, package_type, status)
    VALUES ('zz@example.invalid', 'Zz Ev Future', v_today + 3, 'starter', 'active') RETURNING id INTO v_future;
  INSERT INTO public.events (organizer_email, event_name, event_date, package_type, status)
    VALUES ('zz@example.invalid', 'Zz Ev Past', v_today - 3, 'starter', 'active') RETURNING id INTO v_past;
  INSERT INTO public.events (organizer_email, event_name, event_date, package_type, status, expires_at)
    VALUES ('zz@example.invalid', 'Zz Ev Expired', v_today, 'starter', 'active', now() - interval '1 hour') RETURNING id INTO v_expired;
  INSERT INTO public.events (organizer_email, event_name, event_date, package_type, status)
    VALUES ('zz@example.invalid', 'Zz Ev Pending', v_today, 'starter', 'pending_payment') RETURNING id INTO v_pending;
  INSERT INTO public.events (organizer_email, event_name, event_date, package_type, status)
    VALUES ('zz@example.invalid', 'Zz Ev Cancelled', v_today, 'starter', 'cancelled') RETURNING id INTO v_cancelled;

  v_badge := public.admin_set_event_badge(v_ok, 'Zz Ev OK', 'Attended Zz Ev OK.');

  steps := ARRAY[
    'ROLE', 'admin', '',
    'the helper made a one-off event badge linked to the event',
      format($q$SELECT EXISTS (SELECT 1 FROM public.events e JOIN public.badge_definitions b ON b.id = e.badge_id
                  WHERE e.id = %L AND b.category = 'event' AND b.ladder_id IS NULL AND b.name = 'Zz Ev OK')$q$, v_ok), 'TRUE',

    'ROLE', 'u1', '',
    'scanning an active event today works',
      format(v_call, v_ok), '',
    'the check-in is recorded under me',
      format($q$SELECT count(*) = 1 FROM public.event_checkins WHERE event_id = %L AND user_id = %L$q$, v_ok, v_tu1), 'TRUE',
    'I earned the event badge',
      format($q$SELECT count(*) = 1 FROM public.user_badges WHERE user_id = %L AND badge_id = %L$q$, v_tu1, v_badge), 'TRUE',
    'my badge count went up to 1',
      format($q$SELECT badge_count = 1 FROM public.users WHERE id = %L$q$, v_tu1), 'TRUE',
    'the scan made an event post: no photo, no ratings, no place, with the event name',
      format($q$SELECT count(*) = 1 FROM public.posts WHERE user_id = %L AND event_id = %L AND is_event_checkin
                  AND photo_url IS NULL AND star_rating IS NULL AND difficulty_rating IS NULL
                  AND location_id IS NULL AND event_name = 'Zz Ev OK' AND is_deleted = false$q$, v_tu1, v_ok), 'TRUE',
    'the badge and the event check-in are linked to that post',
      format($q$SELECT (SELECT count(*) FROM public.user_badges ub JOIN public.posts p ON p.id = ub.post_id
                          WHERE ub.user_id = %L AND ub.badge_id = %L AND p.event_id = %L) = 1
                    AND (SELECT count(*) FROM public.event_checkins ec JOIN public.posts p ON p.id = ec.post_id
                          WHERE ec.user_id = %L AND ec.event_id = %L) = 1$q$, v_tu1, v_badge, v_ok, v_tu1, v_ok), 'TRUE',
    'an event post does not count in my check-in number',
      format($q$SELECT total_checkins = 0 FROM public.users WHERE id = %L$q$, v_tu1), 'TRUE',
    'a post without a photo is refused (the app cannot make an event post)',
      format($q$INSERT INTO public.posts (user_id, location_id, message, star_rating, difficulty_rating, is_event_checkin, event_name)
                  VALUES (%L, %L, 'zz-ev-nophoto', 3, 3, true, 'Fake')$q$, v_tu1, v_loc), 'posts_normal_or_event',
    'a normal check-in works, and a made-up event name is wiped',
      format($q$INSERT INTO public.posts (user_id, location_id, photo_url, message, star_rating, difficulty_rating, event_name)
                  VALUES (%L, %L, 'https://example.invalid/e.jpg', 'zz-ev-real', 4, 3, 'Fake')$q$, v_tu1, v_loc), '',
    'the normal post has no event name and is not an event post',
      $q$SELECT event_name IS NULL AND is_event_checkin = false FROM public.posts WHERE message = 'zz-ev-real'$q$, 'TRUE',
    'the place counted only the real check-in',
      format($q$SELECT total_checkins = 1 FROM public.locations WHERE id = %L$q$, v_loc), 'TRUE',
    'my check-in number counts only the real check-in',
      format($q$SELECT total_checkins = 1 FROM public.users WHERE id = %L$q$, v_tu1), 'TRUE',
    'I can edit the message of my event post',
      format($q$UPDATE public.posts SET message = 'see you there' WHERE user_id = %L AND event_id = %L$q$, v_tu1, v_ok), '',
    'but I cannot change its event name',
      format($q$UPDATE public.posts SET event_name = 'Other' WHERE user_id = %L AND event_id = %L$q$, v_tu1, v_ok), 'Only the message',
    'but I cannot turn it into a normal post',
      format($q$UPDATE public.posts SET is_event_checkin = false WHERE user_id = %L AND event_id = %L$q$, v_tu1, v_ok), 'Only the message',
    'an event from yesterday (the day-after window) with no badge works',
      format($q$SELECT (public.checkin_to_event(%L) IS NOT NULL)$q$, v_nobadge), 'TRUE',
    'scanning the same event again is refused',
      format(v_call, v_ok), 'already checked in',
    'and no second badge was given',
      format($q$SELECT count(*) = 1 FROM public.user_badges WHERE user_id = %L AND badge_id = %L$q$, v_tu1, v_badge), 'TRUE',
    'that scan is recorded and gave no extra badge',
      format($q$SELECT count(*) = 1 FROM public.event_checkins WHERE event_id = %L AND user_id = %L$q$, v_nobadge, v_tu1), 'TRUE',

    'I can delete my event post',
      format($q$SELECT public.delete_my_post(id) FROM public.posts WHERE user_id = %L AND event_id = %L$q$, v_tu1, v_ok), '',
    'it is hidden, but my check-in number and the place are unchanged',
      format($q$SELECT (SELECT is_deleted FROM public.posts WHERE user_id = %L AND event_id = %L)
                    AND (SELECT total_checkins = 1 FROM public.users WHERE id = %L)
                    AND (SELECT total_checkins = 1 FROM public.locations WHERE id = %L)$q$, v_tu1, v_ok, v_tu1, v_loc), 'TRUE',
    'the badge stays after deleting the post',
      format($q$SELECT count(*) = 1 FROM public.user_badges WHERE user_id = %L AND badge_id = %L$q$, v_tu1, v_badge), 'TRUE',
    'an event that has not started is refused with its date',
      format(v_call, v_future), 'has not started yet',
    'an event two or more days ago is refused',
      format(v_call, v_past), 'has ended',
    'an expired QR code is refused',
      format(v_call, v_expired), 'has ended',
    'an unpaid event is refused',
      format(v_call, v_pending), 'not open for check-ins',
    'a cancelled event is refused',
      format(v_call, v_cancelled), 'not open for check-ins',
    'a random id is refused',
      format(v_call, gen_random_uuid()), 'not a Wheeln event',
    'no id is refused',
      $q$SELECT public.checkin_to_event(NULL)$q$, 'not a Wheeln event',
    'refused scans left no check-in rows',
      format($q$SELECT count(*) = 0 FROM public.event_checkins WHERE user_id = %L AND event_id IN (%L, %L, %L, %L, %L)$q$,
             v_tu1, v_future, v_past, v_expired, v_pending, v_cancelled), 'TRUE',

    'I cannot write event check-ins directly',
      format($q$INSERT INTO public.event_checkins (user_id, event_id) VALUES (%L, %L)$q$, v_tu1, v_future), 'row-level security',
    'I cannot hand myself a badge',
      format($q$INSERT INTO public.user_badges (user_id, badge_id) VALUES (%L, %L)$q$, v_tu1, v_badge), 'row-level security',
    'I cannot read the events table (organizer email and payment details stay private)',
      $q$SELECT count(*) = 0 FROM public.events$q$, 'TRUE',
    'I cannot run the admin badge helper',
      format($q$SELECT public.admin_set_event_badge(%L, 'x', 'y')$q$, v_ok), 'permission denied',

    'ROLE', 'u2', '',
    'another person can scan the same event',
      format(v_call, v_ok), '',
    'ROLE', 'admin', '',
    'scan counts are right: 2 on the OK event, 1 on the no-badge event, 0 on a refused one',
      format($q$SELECT (SELECT qr_scan_count FROM public.events WHERE id = %L) = 2
                  AND (SELECT qr_scan_count FROM public.events WHERE id = %L) = 1
                  AND (SELECT qr_scan_count FROM public.events WHERE id = %L) = 0$q$, v_ok, v_nobadge, v_future), 'TRUE',
    'suspend the second person',
      format($q$UPDATE public.users SET is_suspended = true WHERE id = %L$q$, v_tu2), '',
    'ROLE', 'u2', '',
    'a suspended person cannot scan',
      format(v_call, v_nobadge), 'cannot check in',

    'ROLE', 'admin', '',
    'recounting ladder badges leaves the event badge alone',
      format($q$SELECT public.admin_recompute_badges(%L)$q$, v_tu1), '',
    'the event badge is still there after the recount',
      format($q$SELECT count(*) = 1 FROM public.user_badges WHERE user_id = %L AND badge_id = %L$q$, v_tu1, v_badge), 'TRUE',

    'ROLE', 'anon', '',
    'a signed-out caller cannot scan',
      format(v_call, v_ok), 'permission denied'
  ];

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

  RAISE EXCEPTION E'TEST REPORT (this error is on purpose, nothing was saved). % passed, % need a look.%',
    v_pass, v_bad, res;
END;
$$;
