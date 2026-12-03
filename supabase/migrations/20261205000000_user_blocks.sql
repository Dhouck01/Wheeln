-- ============================================================
--  WHEELN — Block people
--
--  * user_blocks: who you have blocked. Only you can see your list.
--  * Either direction counts. Two people with a block between them do not see
--    each other's check-ins or comments, and cannot like, comment on or
--    friend-request each other. Blocking removes any friendship or request.
--  * Signed-out visitors can no longer read check-ins or comments.
--  * Removes the unused view v_feed, which showed every check-in without
--    applying any of these rules.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

DROP VIEW IF EXISTS public.v_feed;

CREATE TABLE IF NOT EXISTS public.user_blocks (
  blocker_user_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  blocked_user_id uuid NOT NULL REFERENCES public.users (id) ON DELETE CASCADE,
  created_at      timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_user_id, blocked_user_id),
  CHECK (blocker_user_id <> blocked_user_id)
);

CREATE INDEX IF NOT EXISTS idx_user_blocks_blocked ON public.user_blocks (blocked_user_id);

ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_blocks: read own"   ON public.user_blocks;
DROP POLICY IF EXISTS "user_blocks: insert own" ON public.user_blocks;
DROP POLICY IF EXISTS "user_blocks: delete own" ON public.user_blocks;

CREATE POLICY "user_blocks: read own"
  ON public.user_blocks FOR SELECT TO authenticated
  USING (blocker_user_id = public.current_user_id());

CREATE POLICY "user_blocks: insert own"
  ON public.user_blocks FOR INSERT TO authenticated
  WITH CHECK (blocker_user_id = public.current_user_id());

CREATE POLICY "user_blocks: delete own"
  ON public.user_blocks FOR DELETE TO authenticated
  USING (blocker_user_id = public.current_user_id());

-- Blocking ends any friendship or pending request, whoever sent it
CREATE OR REPLACE FUNCTION public.remove_friendship_on_block()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  DELETE FROM public.friends
   WHERE (requester_id = NEW.blocker_user_id AND addressee_id = NEW.blocked_user_id)
      OR (requester_id = NEW.blocked_user_id AND addressee_id = NEW.blocker_user_id);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_remove_friendship_on_block ON public.user_blocks;
CREATE TRIGGER trg_remove_friendship_on_block
  AFTER INSERT ON public.user_blocks
  FOR EACH ROW EXECUTE FUNCTION public.remove_friendship_on_block();

-- Is there a block between me and this person, in either direction?
CREATE OR REPLACE FUNCTION public.blocked_with(p_user_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_blocks b
     WHERE (b.blocker_user_id = public.current_user_id() AND b.blocked_user_id = p_user_id)
        OR (b.blocked_user_id = public.current_user_id() AND b.blocker_user_id = p_user_id))
$$;

-- The same, for whoever wrote a check-in
CREATE OR REPLACE FUNCTION public.blocked_with_post_author(p_post_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE(
    (SELECT public.blocked_with(p.user_id) FROM public.posts p WHERE p.id = p_post_id), false)
$$;

REVOKE ALL ON FUNCTION public.blocked_with(uuid), public.blocked_with_post_author(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.blocked_with(uuid), public.blocked_with_post_author(uuid) TO authenticated;

-- RESTRICTIVE rules apply on top of the existing ones
DROP POLICY IF EXISTS "posts: hide blocked"            ON public.posts;
DROP POLICY IF EXISTS "comments: hide blocked"         ON public.comments;
DROP POLICY IF EXISTS "likes: not across a block"      ON public.likes;
DROP POLICY IF EXISTS "comments: not across a block"   ON public.comments;
DROP POLICY IF EXISTS "friends: not across a block"    ON public.friends;
DROP POLICY IF EXISTS "posts: signed-in readers only"    ON public.posts;
DROP POLICY IF EXISTS "comments: signed-in readers only" ON public.comments;

CREATE POLICY "posts: hide blocked"
  ON public.posts AS RESTRICTIVE FOR SELECT TO authenticated
  USING (NOT public.blocked_with(user_id));

CREATE POLICY "comments: hide blocked"
  ON public.comments AS RESTRICTIVE FOR SELECT TO authenticated
  USING (NOT public.blocked_with(user_id));

CREATE POLICY "likes: not across a block"
  ON public.likes AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK (NOT public.blocked_with_post_author(post_id));

CREATE POLICY "comments: not across a block"
  ON public.comments AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK (NOT public.blocked_with_post_author(post_id));

CREATE POLICY "friends: not across a block"
  ON public.friends AS RESTRICTIVE FOR INSERT TO authenticated
  WITH CHECK (NOT public.blocked_with(addressee_id));

CREATE POLICY "posts: signed-in readers only"
  ON public.posts AS RESTRICTIVE FOR SELECT TO anon
  USING (false);

CREATE POLICY "comments: signed-in readers only"
  ON public.comments AS RESTRICTIVE FOR SELECT TO anon
  USING (false);
