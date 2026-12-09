-- ============================================================
--  WHEELN — Suggest a place, and report a problem with a place
--
--  1. suggest_place(...)  saves a new place for you to review. It starts
--     hidden (admin_approved = false), nobody sees it until you approve it.
--     Max 5 suggestions per person per rolling 24 hours. Suspended accounts
--     are refused. Names and notes go through the word filter.
--  2. place_reports       "Closed", "Wrong info", "Duplicate", "Other" on an
--     approved place. Only the person who sent it can read it. One open
--     report per person per place, max 10 a day.
--  3. Email alerts to support@wheeln.app through Resend for both (same key
--     as the report alerts, in Supabase Vault as resend_api_key). place_alerts
--     logs what happened (only you can see it). Max 20 emails an hour.
--
--  Moderation, in the Supabase SQL editor (the alert emails include the
--  exact lines):
--    Approve a suggestion:  UPDATE public.locations SET admin_approved = true  WHERE id = '<id>';
--    Hide a closed place:   UPDATE public.locations SET admin_approved = false WHERE id = '<id>';
--    Close a place report:  UPDATE public.place_reports SET resolved_at = now() WHERE id = '<id>';
--    Open place reports:    SELECT * FROM public.place_reports WHERE resolved_at IS NULL;
--    Check alerts:          SELECT * FROM public.place_alerts ORDER BY created_at DESC LIMIT 20;
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

CREATE EXTENSION IF NOT EXISTS pg_net;


-- ============================================================
-- 1. SUGGEST A PLACE
-- ============================================================

-- Counts my suggestions in the last 24 hours. Runs with extra rights because
-- hidden places cannot be read by the app.
CREATE OR REPLACE FUNCTION public.recent_place_suggestions_by_me()
RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT count(*)::integer FROM public.locations
   WHERE submitted_by_user_id = public.current_user_id()
     AND created_at > now() - interval '24 hours'
$$;

-- True if a place with this name already exists in the state, hidden or not
CREATE OR REPLACE FUNCTION public.place_name_taken(p_name text, p_state text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.locations
                  WHERE lower(name) = lower(btrim(p_name))
                    AND upper(coalesce(state, '')) = upper(btrim(p_state)))
$$;

REVOKE ALL ON FUNCTION public.recent_place_suggestions_by_me() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.place_name_taken(text, text)     FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.recent_place_suggestions_by_me() TO authenticated;
GRANT EXECUTE ON FUNCTION public.place_name_taken(text, text)     TO authenticated;

-- Runs as the signed-in person (SECURITY INVOKER), so the existing rules on
-- locations apply: forced hidden, zero counters, submitter set, word filter.
CREATE OR REPLACE FUNCTION public.suggest_place(
  p_name    text,
  p_type    text,
  p_state   text,
  p_city    text DEFAULT NULL,
  p_website text DEFAULT NULL,
  p_note    text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
  v_name    text := btrim(coalesce(p_name, ''));
  v_state   text := upper(btrim(coalesce(p_state, '')));
  v_city    text := nullif(btrim(coalesce(p_city, '')), '');
  v_website text := nullif(btrim(coalesce(p_website, '')), '');
  v_note    text := nullif(btrim(coalesce(p_note, '')), '');
BEGIN
  IF public.current_user_id() IS NULL THEN
    RAISE EXCEPTION 'Sign in to suggest a place';
  END IF;
  IF public.am_i_suspended() THEN
    RAISE EXCEPTION 'Your account cannot suggest places right now';
  END IF;
  IF char_length(v_name) < 3 OR char_length(v_name) > 80 THEN
    RAISE EXCEPTION 'The place name needs 3 to 80 characters';
  END IF;
  IF p_type IS NULL OR p_type NOT IN (
       'track', 'autocross', 'drag_strip', 'off_road_trail', 'off_road_park',
       'karting', 'moto_track', 'rock_crawl', 'overlanding', 'gravel_ride') THEN
    RAISE EXCEPTION 'Pick what kind of place it is';
  END IF;
  IF v_state !~ '^[A-Z]{2}$' THEN
    RAISE EXCEPTION 'Pick a state';
  END IF;
  IF v_city IS NOT NULL AND char_length(v_city) > 60 THEN
    RAISE EXCEPTION 'The town name is too long';
  END IF;
  IF v_website IS NOT NULL AND (char_length(v_website) > 200 OR v_website !~* '^https?://') THEN
    RAISE EXCEPTION 'The website must start with http:// or https://';
  END IF;
  IF v_note IS NOT NULL AND char_length(v_note) > 300 THEN
    RAISE EXCEPTION 'The note can be up to 300 characters';
  END IF;
  IF public.place_name_taken(v_name, v_state) THEN
    RAISE EXCEPTION 'That place is already on Wheeln, or already suggested';
  END IF;
  IF public.recent_place_suggestions_by_me() >= 5 THEN
    RAISE EXCEPTION 'You can suggest up to 5 places a day. Try again tomorrow';
  END IF;

  INSERT INTO public.locations (name, type, state, city, website, description, country,
                                latitude, longitude, admin_approved)
  VALUES (v_name, p_type::location_type_enum, v_state, v_city, v_website, v_note, 'US',
          NULL, NULL, false);
END;
$$;

REVOKE ALL ON FUNCTION public.suggest_place(text, text, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.suggest_place(text, text, text, text, text, text) TO authenticated;


-- ============================================================
-- 2. REPORT A PROBLEM WITH A PLACE
-- ============================================================

CREATE TABLE IF NOT EXISTS public.place_reports (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  location_id      uuid NOT NULL REFERENCES public.locations (id) ON DELETE CASCADE,
  reporter_user_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  reason           text NOT NULL CHECK (reason IN ('closed', 'wrong_info', 'duplicate', 'other')),
  note             text CHECK (char_length(note) <= 300),
  resolved_at      timestamptz,  -- you fill this in once handled
  created_at       timestamptz NOT NULL DEFAULT now()
);

-- One open report per person per place
CREATE UNIQUE INDEX IF NOT EXISTS uq_place_reports_open
  ON public.place_reports (reporter_user_id, location_id) WHERE resolved_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_place_reports_open
  ON public.place_reports (created_at) WHERE resolved_at IS NULL;

ALTER TABLE public.place_reports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "place_reports: read own"   ON public.place_reports;
DROP POLICY IF EXISTS "place_reports: insert own" ON public.place_reports;

CREATE POLICY "place_reports: read own"
  ON public.place_reports FOR SELECT
  TO authenticated
  USING (reporter_user_id = public.current_user_id());

-- The place must be one the person can see (approved)
CREATE POLICY "place_reports: insert own"
  ON public.place_reports FOR INSERT
  TO authenticated
  WITH CHECK (
    reporter_user_id = public.current_user_id()
    AND EXISTS (SELECT 1 FROM public.locations l
                 WHERE l.id = place_reports.location_id AND l.admin_approved = true)
  );

CREATE OR REPLACE FUNCTION public.guard_place_report_insert()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    NEW.resolved_at := NULL;
    NEW.created_at  := now();
    NEW.note        := nullif(btrim(coalesce(NEW.note, '')), '');
    IF public.am_i_suspended() THEN
      RAISE EXCEPTION 'Your account cannot send reports right now';
    END IF;
    IF (SELECT count(*) FROM public.place_reports
         WHERE reporter_user_id = NEW.reporter_user_id
           AND created_at > now() - interval '24 hours') >= 10 THEN
      RAISE EXCEPTION 'You can send up to 10 place reports a day. Try again tomorrow';
    END IF;
    IF public.contains_blocked_word(NEW.note) THEN
      RAISE EXCEPTION 'That contains words that are not allowed';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_place_report_insert ON public.place_reports;
CREATE TRIGGER trg_guard_place_report_insert
  BEFORE INSERT ON public.place_reports
  FOR EACH ROW EXECUTE FUNCTION public.guard_place_report_insert();


-- ============================================================
-- 3. EMAIL ALERTS
-- ============================================================

CREATE TABLE IF NOT EXISTS public.place_alerts (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  kind       text NOT NULL CHECK (kind IN ('suggestion', 'report')),
  ref_id     uuid NOT NULL,
  status     text NOT NULL CHECK (status IN ('queued', 'no key', 'hourly limit')),
  created_at timestamptz NOT NULL DEFAULT now()
);

-- RLS on with no rules: the app cannot read or write it
ALTER TABLE public.place_alerts ENABLE ROW LEVEL SECURITY;

-- Shared by both triggers. Returns the Resend key, or NULL after logging why not.
CREATE OR REPLACE FUNCTION public.place_alert_key(p_kind text, p_ref uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_key text;
BEGIN
  IF (SELECT count(*) FROM public.place_alerts
       WHERE status = 'queued' AND created_at > now() - interval '1 hour') >= 20 THEN
    INSERT INTO public.place_alerts (kind, ref_id, status) VALUES (p_kind, p_ref, 'hourly limit');
    RETURN NULL;
  END IF;
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'resend_api_key';
  IF v_key IS NULL THEN
    INSERT INTO public.place_alerts (kind, ref_id, status) VALUES (p_kind, p_ref, 'no key');
    RETURN NULL;
  END IF;
  RETURN v_key;
END;
$$;

REVOKE ALL ON FUNCTION public.place_alert_key(text, uuid) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.send_place_suggestion_alert()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_key  text;
  v_who  text;
  v_body text;
BEGIN
  -- Only places suggested through the app (the SQL editor and seed files leave this empty)
  IF NEW.submitted_by_user_id IS NULL OR NEW.admin_approved THEN
    RETURN NEW;
  END IF;

  v_key := public.place_alert_key('suggestion', NEW.id);
  IF v_key IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT username INTO v_who FROM public.users WHERE id = NEW.submitted_by_user_id;

  v_body := concat_ws(E'\n',
    'A new place was suggested.',
    '',
    'Name: ' || NEW.name,
    'Type: ' || NEW.type::text,
    'Town: ' || coalesce(NEW.city, '(none)'),
    'State: ' || coalesce(NEW.state, '?'),
    'Website: ' || coalesce(NEW.website, '(none)'),
    'Note: ' || coalesce(NEW.description, '(none)'),
    'Suggested by: ' || coalesce(v_who, '?'),
    '',
    'In the Supabase SQL editor:',
    '',
    'Approve it:',
    format('UPDATE public.locations SET admin_approved = true WHERE id = ''%s'';', NEW.id),
    '',
    'Reject it (deletes it):',
    format('DELETE FROM public.locations WHERE id = ''%s'' AND admin_approved = false;', NEW.id)
  );

  PERFORM net.http_post(
    url     := 'https://api.resend.com/emails',
    headers := jsonb_build_object(
      'Authorization', 'Bearer ' || v_key,
      'Content-Type', 'application/json'),
    body    := jsonb_build_object(
      'from', 'Wheeln alerts <alerts@wheeln.app>',
      'to', jsonb_build_array('support@wheeln.app'),
      'subject', 'Wheeln place suggestion: ' || NEW.name,
      'text', v_body)
  );

  INSERT INTO public.place_alerts (kind, ref_id, status) VALUES ('suggestion', NEW.id, 'queued');
  RETURN NEW;
EXCEPTION WHEN others THEN
  -- An alert problem must never stop someone suggesting a place
  RAISE WARNING 'Place suggestion alert failed: %', SQLERRM;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.send_place_report_alert()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_key      text;
  v_reporter text;
  v_place    text;
  v_state    text;
  v_body     text;
BEGIN
  v_key := public.place_alert_key('report', NEW.id);
  IF v_key IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT username INTO v_reporter FROM public.users WHERE id = NEW.reporter_user_id;
  SELECT name, state INTO v_place, v_state FROM public.locations WHERE id = NEW.location_id;

  v_body := concat_ws(E'\n',
    'A place was reported.',
    '',
    'Place: ' || coalesce(v_place, '?') || ' (' || coalesce(v_state, '?') || ')',
    'Reason: ' || NEW.reason,
    'Note: ' || coalesce(NEW.note, '(none)'),
    'Reported by: ' || coalesce(v_reporter, '?'),
    '',
    'In the Supabase SQL editor:',
    '',
    'Hide the place (if it is closed or a duplicate):',
    format('UPDATE public.locations SET admin_approved = false WHERE id = ''%s'';', NEW.location_id),
    '',
    'Close the report (after fixing, or to dismiss it):',
    format('UPDATE public.place_reports SET resolved_at = now() WHERE id = ''%s'';', NEW.id)
  );

  PERFORM net.http_post(
    url     := 'https://api.resend.com/emails',
    headers := jsonb_build_object(
      'Authorization', 'Bearer ' || v_key,
      'Content-Type', 'application/json'),
    body    := jsonb_build_object(
      'from', 'Wheeln alerts <alerts@wheeln.app>',
      'to', jsonb_build_array('support@wheeln.app'),
      'subject', 'Wheeln place report: ' || coalesce(v_place, '?') || ' (' || NEW.reason || ')',
      'text', v_body)
  );

  INSERT INTO public.place_alerts (kind, ref_id, status) VALUES ('report', NEW.id, 'queued');
  RETURN NEW;
EXCEPTION WHEN others THEN
  RAISE WARNING 'Place report alert failed: %', SQLERRM;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.send_place_suggestion_alert() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.send_place_report_alert()     FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_send_place_suggestion_alert ON public.locations;
CREATE TRIGGER trg_send_place_suggestion_alert
  AFTER INSERT ON public.locations
  FOR EACH ROW EXECUTE FUNCTION public.send_place_suggestion_alert();

DROP TRIGGER IF EXISTS trg_send_place_report_alert ON public.place_reports;
CREATE TRIGGER trg_send_place_report_alert
  AFTER INSERT ON public.place_reports
  FOR EACH ROW EXECUTE FUNCTION public.send_place_report_alert();
