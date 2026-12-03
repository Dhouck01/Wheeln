-- ============================================================
--  WHEELN — Let people delete their own account
--
--  delete_my_account(): permanently removes the signed-in person's login and
--  profile, with their check-ins, comments, likes, friendships, blocks,
--  reports and badges. Place and trail numbers and the like and comment
--  counts on other people's posts are updated. Trails and places they added
--  stay, without their name.
--
--  Photo files are removed by the app first (the database cannot do that).
--  There is no undo.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

CREATE OR REPLACE FUNCTION public.delete_my_account()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_auth uuid := auth.uid();
  v_me   uuid := public.current_user_id();
BEGIN
  IF v_auth IS NULL THEN
    RAISE EXCEPTION 'Sign in first';
  END IF;

  IF v_me IS NOT NULL THEN
    -- Marked deleted first, so the existing triggers correct the counts and
    -- averages. Removing the rows outright would skip that.
    UPDATE public.comments SET is_deleted = true WHERE user_id = v_me AND is_deleted = false;
    UPDATE public.posts    SET is_deleted = true WHERE user_id = v_me AND is_deleted = false;
    DELETE FROM public.likes WHERE user_id = v_me;
    -- Everything else belonging to the person goes with the profile
    DELETE FROM public.users WHERE id = v_me;
  END IF;

  DELETE FROM auth.users WHERE id = v_auth;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_my_account() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_my_account() TO authenticated;
