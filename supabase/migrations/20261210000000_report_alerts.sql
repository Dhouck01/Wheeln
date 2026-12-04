-- ============================================================
--  WHEELN — Email an alert when something is reported
--
--  A new row in content_reports makes the database send an email through
--  Resend to support@wheeln.app.
--
--  * The Resend key is NOT in this file. Save it in Supabase Vault under
--    the name resend_api_key.
--  * report_alerts logs what happened to each alert (only you can see it).
--  * At most 20 emails in any hour. Reports are always saved either way.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
--
--  Check on alerts:
--    SELECT * FROM public.report_alerts ORDER BY created_at DESC LIMIT 20;
--  What Resend answered (kept for a few hours; 200 means accepted):
--    SELECT status_code, content, error_msg FROM net._http_response
--     ORDER BY created DESC LIMIT 5;
-- ============================================================

CREATE EXTENSION IF NOT EXISTS pg_net;

CREATE TABLE IF NOT EXISTS public.report_alerts (
  report_id  uuid PRIMARY KEY REFERENCES public.content_reports (id) ON DELETE CASCADE,
  status     text NOT NULL CHECK (status IN ('queued', 'no key', 'hourly limit')),
  created_at timestamptz NOT NULL DEFAULT now()
);

-- RLS on with no rules: the app cannot read or write it
ALTER TABLE public.report_alerts ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.send_report_alert()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_key      text;
  v_reporter text;
  v_author   text;
  v_author_id uuid;
  v_content  text;
  v_photo    text;
  v_kind     text;
  v_table    text;
  v_target   uuid;
  v_body     text;
BEGIN
  IF (SELECT count(*) FROM public.report_alerts
       WHERE status = 'queued' AND created_at > now() - interval '1 hour') >= 20 THEN
    INSERT INTO public.report_alerts (report_id, status) VALUES (NEW.id, 'hourly limit');
    RETURN NEW;
  END IF;

  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'resend_api_key';
  IF v_key IS NULL THEN
    INSERT INTO public.report_alerts (report_id, status) VALUES (NEW.id, 'no key');
    RETURN NEW;
  END IF;

  SELECT username INTO v_reporter FROM public.users WHERE id = NEW.reporter_user_id;

  IF NEW.post_id IS NOT NULL THEN
    v_kind := 'check-in';  v_table := 'posts';  v_target := NEW.post_id;
    SELECT u.username, u.id, p.message, p.photo_url
      INTO v_author, v_author_id, v_content, v_photo
      FROM public.posts p JOIN public.users u ON u.id = p.user_id
     WHERE p.id = NEW.post_id;
  ELSE
    v_kind := 'comment';  v_table := 'comments';  v_target := NEW.comment_id;
    SELECT u.username, u.id, c.message
      INTO v_author, v_author_id, v_content
      FROM public.comments c JOIN public.users u ON u.id = c.user_id
     WHERE c.id = NEW.comment_id;
  END IF;

  v_body := concat_ws(E'\n',
    'A ' || v_kind || ' was reported.',
    '',
    'Reason: ' || NEW.reason,
    'Note: ' || coalesce(NEW.note, '(none)'),
    'Posted by: ' || coalesce(v_author, '?'),
    'Reported by: ' || coalesce(v_reporter, '?'),
    'Text: ' || coalesce(v_content, '(no message)'),
    'Photo: ' || v_photo,  -- left out for comments
    '',
    'In the Supabase SQL editor:',
    '',
    'Remove it:',
    format('UPDATE public.%s SET is_deleted = true WHERE id = ''%s'';', v_table, v_target),
    '',
    'Close the report (after removing, or to dismiss it):',
    format('UPDATE public.content_reports SET resolved_at = now() WHERE id = ''%s'';', NEW.id),
    '',
    'Suspend the person:',
    format('UPDATE public.users SET is_suspended = true WHERE id = ''%s'';', v_author_id)
  );

  PERFORM net.http_post(
    url     := 'https://api.resend.com/emails',
    headers := jsonb_build_object(
      'Authorization', 'Bearer ' || v_key,
      'Content-Type', 'application/json'),
    body    := jsonb_build_object(
      'from', 'Wheeln alerts <alerts@wheeln.app>',
      'to', jsonb_build_array('support@wheeln.app'),
      'subject', 'Wheeln report: ' || v_kind || ' (' || NEW.reason || ')',
      'text', v_body)
  );

  INSERT INTO public.report_alerts (report_id, status) VALUES (NEW.id, 'queued');
  RETURN NEW;
EXCEPTION WHEN others THEN
  -- An alert problem must never stop someone reporting
  RAISE WARNING 'Report alert failed: %', SQLERRM;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.send_report_alert() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_send_report_alert ON public.content_reports;
CREATE TRIGGER trg_send_report_alert
  AFTER INSERT ON public.content_reports
  FOR EACH ROW EXECUTE FUNCTION public.send_report_alert();
