-- ============================================================
--  WHEELN — Remember who agreed to the terms
--
--  terms_acceptances: one row per person per terms version, with the date.
--  A signed-in person can add and read only their own, and cannot change or
--  delete them. Rows go when the account is deleted.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

CREATE TABLE IF NOT EXISTS public.terms_acceptances (
  user_id     uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  version     text NOT NULL CHECK (char_length(version) BETWEEN 1 AND 40),
  accepted_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, version)
);

-- The date is always the database's, whatever the app sends
CREATE OR REPLACE FUNCTION public.guard_terms_acceptance_insert()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    NEW.accepted_at := now();
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_terms_acceptance_insert ON public.terms_acceptances;
CREATE TRIGGER trg_guard_terms_acceptance_insert
  BEFORE INSERT ON public.terms_acceptances
  FOR EACH ROW EXECUTE FUNCTION public.guard_terms_acceptance_insert();

ALTER TABLE public.terms_acceptances ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "terms_acceptances: read own"   ON public.terms_acceptances;
DROP POLICY IF EXISTS "terms_acceptances: insert own" ON public.terms_acceptances;

CREATE POLICY "terms_acceptances: read own"
  ON public.terms_acceptances FOR SELECT TO authenticated
  USING (user_id = public.current_user_id());

CREATE POLICY "terms_acceptances: insert own"
  ON public.terms_acceptances FOR INSERT TO authenticated
  WITH CHECK (user_id = public.current_user_id());
