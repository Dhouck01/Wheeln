-- ============================================================
--  WHEELN — Report check-ins and comments
--
--  * content_reports: a signed-in person can report someone else's check-in
--    or comment. They can read their own reports, never change or delete one.
--  * What you reported is hidden from you (everyone else still sees it).
--  * A suspended account cannot check in or comment.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
--
--  ----- Reviewing reports (run these yourself, as needed) -----
--  Open reports:
--    SELECT r.id, r.created_at, r.reason, r.note, r.post_id, r.comment_id,
--           COALESCE(pu.username, cu.username) AS author,
--           COALESCE(pu.id, cu.id)             AS author_id,
--           COALESCE(c.message, p.message)     AS message,
--           p.photo_url
--      FROM public.content_reports r
--      LEFT JOIN public.posts p     ON p.id = r.post_id
--      LEFT JOIN public.users pu    ON pu.id = p.user_id
--      LEFT JOIN public.comments c  ON c.id = r.comment_id
--      LEFT JOIN public.users cu    ON cu.id = c.user_id
--     WHERE r.resolved_at IS NULL
--     ORDER BY r.created_at;
--  Remove a check-in:  UPDATE public.posts    SET is_deleted = true WHERE id = '<post_id>';
--  Remove a comment:   UPDATE public.comments SET is_deleted = true WHERE id = '<comment_id>';
--  Close a report (after removing, or to dismiss it):
--    UPDATE public.content_reports SET resolved_at = now() WHERE id = '<report id>';
--  Suspend:            UPDATE public.users SET is_suspended = true  WHERE id = '<author_id>';
--  Lift a suspension:  UPDATE public.users SET is_suspended = false WHERE id = '<author_id>';
-- ============================================================

CREATE TABLE IF NOT EXISTS public.content_reports (
  id               uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reporter_user_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  post_id          uuid REFERENCES public.posts (id) ON DELETE CASCADE,
  comment_id       uuid REFERENCES public.comments (id) ON DELETE CASCADE,
  reason           text NOT NULL CHECK (reason IN ('offensive', 'spam', 'unsafe', 'other')),
  note             text CHECK (char_length(note) <= 300),
  resolved_at      timestamptz,  -- you fill this in once handled
  created_at       timestamptz NOT NULL DEFAULT now(),
  CHECK (num_nonnulls(post_id, comment_id) = 1),
  UNIQUE (reporter_user_id, post_id),
  UNIQUE (reporter_user_id, comment_id)
);

CREATE INDEX IF NOT EXISTS idx_content_reports_open
  ON public.content_reports (created_at) WHERE resolved_at IS NULL;

CREATE OR REPLACE FUNCTION public.guard_content_report_insert()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    NEW.resolved_at := NULL;
    NEW.created_at  := now();
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_content_report_insert ON public.content_reports;
CREATE TRIGGER trg_guard_content_report_insert
  BEFORE INSERT ON public.content_reports
  FOR EACH ROW EXECUTE FUNCTION public.guard_content_report_insert();

ALTER TABLE public.content_reports ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "content_reports: read own"   ON public.content_reports;
DROP POLICY IF EXISTS "content_reports: insert own" ON public.content_reports;

CREATE POLICY "content_reports: read own"
  ON public.content_reports FOR SELECT
  TO authenticated
  USING (reporter_user_id = public.current_user_id());

-- Only something you can see, and not your own
CREATE POLICY "content_reports: insert own"
  ON public.content_reports FOR INSERT
  TO authenticated
  WITH CHECK (
    reporter_user_id = public.current_user_id()
    AND (content_reports.post_id IS NULL OR EXISTS (
      SELECT 1 FROM public.posts p
       WHERE p.id = content_reports.post_id AND p.user_id <> public.current_user_id()))
    AND (content_reports.comment_id IS NULL OR EXISTS (
      SELECT 1 FROM public.comments c
       WHERE c.id = content_reports.comment_id AND c.user_id <> public.current_user_id()))
  );

-- ---------- hide what you reported from yourself ----------
-- These look up your reports through functions that skip the rules on
-- content_reports; asking directly would make the rules loop on each other.
CREATE OR REPLACE FUNCTION public.i_reported_post(p_post_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.content_reports r
                  WHERE r.post_id = p_post_id AND r.reporter_user_id = public.current_user_id())
$$;

CREATE OR REPLACE FUNCTION public.i_reported_comment(p_comment_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.content_reports r
                  WHERE r.comment_id = p_comment_id AND r.reporter_user_id = public.current_user_id())
$$;

REVOKE ALL ON FUNCTION public.i_reported_post(uuid), public.i_reported_comment(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.i_reported_post(uuid), public.i_reported_comment(uuid) TO authenticated;

-- RESTRICTIVE: applies on top of the existing read rules
DROP POLICY IF EXISTS "posts: hide ones I reported"    ON public.posts;
DROP POLICY IF EXISTS "comments: hide ones I reported" ON public.comments;

CREATE POLICY "posts: hide ones I reported"
  ON public.posts AS RESTRICTIVE FOR SELECT
  TO authenticated
  USING (NOT public.i_reported_post(id));

CREATE POLICY "comments: hide ones I reported"
  ON public.comments AS RESTRICTIVE FOR SELECT
  TO authenticated
  USING (NOT public.i_reported_comment(id));

-- ---------- suspended accounts cannot post ----------
CREATE OR REPLACE FUNCTION public.block_suspended_writes()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF current_user = 'authenticated' THEN
    IF public.am_i_suspended() THEN
      RAISE EXCEPTION 'Your account is suspended, so you cannot post right now';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_block_suspended_post ON public.posts;
CREATE TRIGGER trg_block_suspended_post
  BEFORE INSERT ON public.posts
  FOR EACH ROW EXECUTE FUNCTION public.block_suspended_writes();

DROP TRIGGER IF EXISTS trg_block_suspended_comment ON public.comments;
CREATE TRIGGER trg_block_suspended_comment
  BEFORE INSERT ON public.comments
  FOR EACH ROW EXECUTE FUNCTION public.block_suspended_writes();
