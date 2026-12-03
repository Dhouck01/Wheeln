-- ============================================================
--  WHEELN — Let the owner delete an account on request
--
--  * remove_account(): the shared removal steps. Used by the in-app button
--    (delete_my_account) and by the owner's command, so they cannot differ.
--  * admin_find_account(email): look first. Changes nothing.
--  * admin_delete_account(email, username): both must match one account.
--  Only the SQL editor can run the admin commands. See
--  docs/ADMIN_ACCOUNT_DELETION.md. Photo files are removed by hand.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

CREATE OR REPLACE FUNCTION public.remove_account(p_auth_id uuid, p_user_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_user_id IS NOT NULL THEN
    -- Marked deleted first, so the existing triggers correct the counts and
    -- averages. Removing the rows outright would skip that.
    UPDATE public.comments SET is_deleted = true WHERE user_id = p_user_id AND is_deleted = false;
    UPDATE public.posts    SET is_deleted = true WHERE user_id = p_user_id AND is_deleted = false;
    DELETE FROM public.likes WHERE user_id = p_user_id;
    -- Everything else belonging to the person goes with the profile
    DELETE FROM public.users WHERE id = p_user_id;
  END IF;

  DELETE FROM auth.users WHERE id = p_auth_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.delete_my_account()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in first';
  END IF;
  PERFORM public.remove_account(auth.uid(), public.current_user_id());
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_find_account(p_email text)
RETURNS TABLE (username text, joined timestamptz, check_ins bigint, photo_folder uuid)
LANGUAGE sql STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT u.username::text,
         a.created_at,
         (SELECT count(*) FROM public.posts p WHERE p.user_id = u.id AND p.is_deleted = false),
         a.id
    FROM auth.users a
    LEFT JOIN public.users u ON u.auth_id = a.id
   WHERE lower(a.email) = lower(trim(p_email))
$$;

-- For a login with no profile, pass NULL as the username
CREATE OR REPLACE FUNCTION public.admin_delete_account(p_email text, p_username text)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_auth     uuid;
  v_user     uuid;
  v_username text;
  v_count    integer;
BEGIN
  SELECT count(*) INTO v_count FROM auth.users WHERE lower(email) = lower(trim(p_email));
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Found % accounts with that email, so nothing was deleted', v_count;
  END IF;

  SELECT a.id, u.id, u.username INTO v_auth, v_user, v_username
    FROM auth.users a
    LEFT JOIN public.users u ON u.auth_id = a.id
   WHERE lower(a.email) = lower(trim(p_email));

  IF v_username IS DISTINCT FROM p_username THEN
    RAISE EXCEPTION 'The username does not match that email, so nothing was deleted';
  END IF;

  PERFORM public.remove_account(v_auth, v_user);
  RETURN 'Deleted. Photo folder to check in Storage: ' || v_auth;
END;
$$;

-- None of these may be called from the app
REVOKE ALL ON FUNCTION
  public.remove_account(uuid, uuid),
  public.admin_find_account(text),
  public.admin_delete_account(text, text)
  FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.delete_my_account() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_my_account() TO authenticated;
