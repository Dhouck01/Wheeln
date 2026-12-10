-- ============================================================
--  WHEELN — Who is a subscriber ($1/month removes ads)
--
--  * my_subscription(): tells the signed-in person their own status and
--    whether they are premium (no ads). The status column on users stays hidden.
--  * apply_revenuecat_event(event): turns a RevenueCat message ("bought",
--    "renewed", "cancelled", "expired"...) into a status change. Only the
--    server can call it (the webhook Edge Function, supabase/functions/
--    revenuecat-webhook). The app and signed-out visitors cannot.
--  * user_subscriptions: when the current period ends (so a cancelled
--    subscription keeps working until then). subscription_events: the ids of
--    messages already handled, so a repeated message does nothing.
--    Both have RLS on with no rules: the app cannot read or write them.
--
--  Premium means: status is active, cancelled (paid until the end of the
--  period) or past_due (card problem, still inside the paid period), and the
--  period has not ended. Status 'free' is never premium.
--
--  Give yourself or a tester premium by hand (SQL editor):
--    UPDATE public.users SET subscription_status = 'active' WHERE username = '<name>';
--  and back:
--    UPDATE public.users SET subscription_status = 'free' WHERE username = '<name>';
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.user_subscriptions (
  user_id       uuid PRIMARY KEY REFERENCES public.users (id) ON DELETE CASCADE,
  expires_at    timestamptz,
  last_event_at timestamptz NOT NULL
);

CREATE TABLE IF NOT EXISTS public.subscription_events (
  event_id   text PRIMARY KEY,
  user_id    uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  event_type text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.user_subscriptions  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.subscription_events ENABLE ROW LEVEL SECURITY;

CREATE INDEX IF NOT EXISTS idx_subscription_events_user ON public.subscription_events (user_id);


-- ============================================================
-- What the app asks: am I a subscriber?
-- ============================================================
CREATE OR REPLACE FUNCTION public.my_subscription()
RETURNS TABLE (status text, is_premium boolean)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT u.subscription_status::text,
         (u.subscription_status IN ('active', 'cancelled', 'past_due')
          AND coalesce(s.expires_at, 'infinity'::timestamptz) > now())
    FROM public.users u
    LEFT JOIN public.user_subscriptions s ON s.user_id = u.id
   WHERE u.auth_id = auth.uid()
$$;

REVOKE ALL ON FUNCTION public.my_subscription() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.my_subscription() TO authenticated;


-- ============================================================
-- What RevenueCat tells us (called only by the webhook, with the service role)
-- Returns what happened, as text: the new status, or "ignored: <why>".
-- RevenueCat's app_user_id must be the person's login id (auth id).
-- ============================================================
CREATE OR REPLACE FUNCTION public.apply_revenuecat_event(p_event jsonb)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_id     text := p_event ->> 'id';
  v_type   text := p_event ->> 'type';
  v_app    text := p_event ->> 'app_user_id';
  v_ts     timestamptz;
  v_exp    timestamptz;
  v_user   uuid;
  v_status text;
  v_last   timestamptz;
  v_new    integer;
BEGIN
  IF v_id IS NULL OR v_type IS NULL OR v_app IS NULL
     OR (p_event ->> 'event_timestamp_ms') !~ '^[0-9]+$' THEN
    RETURN 'ignored: incomplete message';
  END IF;
  v_ts := to_timestamp((p_event ->> 'event_timestamp_ms')::numeric / 1000);
  IF (p_event ->> 'expiration_at_ms') ~ '^[0-9]+$' THEN
    v_exp := to_timestamp((p_event ->> 'expiration_at_ms')::numeric / 1000);
  END IF;

  v_status := CASE v_type
    WHEN 'INITIAL_PURCHASE'     THEN 'active'
    WHEN 'RENEWAL'              THEN 'active'
    WHEN 'UNCANCELLATION'       THEN 'active'
    WHEN 'PRODUCT_CHANGE'       THEN 'active'
    WHEN 'NON_RENEWING_PURCHASE' THEN 'active'
    WHEN 'CANCELLATION'         THEN 'cancelled'
    WHEN 'BILLING_ISSUE'        THEN 'past_due'
    WHEN 'EXPIRATION'           THEN 'free'
    ELSE NULL
  END;
  IF v_status IS NULL THEN
    RETURN 'ignored: ' || v_type;
  END IF;

  -- Anonymous or unknown ids (anything that is not one of our logins) are skipped
  IF v_app !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
    RETURN 'ignored: not a login id';
  END IF;
  SELECT id INTO v_user FROM public.users WHERE auth_id = v_app::uuid;
  IF v_user IS NULL THEN
    RETURN 'ignored: unknown person';
  END IF;

  -- The same message arriving twice does nothing
  INSERT INTO public.subscription_events (event_id, user_id, event_type)
  VALUES (v_id, v_user, v_type)
  ON CONFLICT (event_id) DO NOTHING;
  GET DIAGNOSTICS v_new = ROW_COUNT;
  IF v_new = 0 THEN
    RETURN 'ignored: already handled';
  END IF;

  -- An older message arriving late must not undo a newer one
  SELECT last_event_at INTO v_last FROM public.user_subscriptions WHERE user_id = v_user;
  IF v_last IS NOT NULL AND v_last >= v_ts THEN
    RETURN 'ignored: older than the current status';
  END IF;

  INSERT INTO public.user_subscriptions (user_id, expires_at, last_event_at)
  VALUES (v_user, v_exp, v_ts)
  ON CONFLICT (user_id) DO UPDATE
    SET expires_at = coalesce(EXCLUDED.expires_at, public.user_subscriptions.expires_at),
        last_event_at = EXCLUDED.last_event_at;

  UPDATE public.users
     SET subscription_status = v_status::subscription_status_enum,
         revenuecat_user_id  = v_app
   WHERE id = v_user;

  RETURN v_status;
END;
$$;

REVOKE ALL ON FUNCTION public.apply_revenuecat_event(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.apply_revenuecat_event(jsonb) TO service_role;
