-- ============================================================
--  WHEELN — Let people delete their own check-ins
--
--  1. delete_my_post(post id): hides your own check-in (is_deleted = true)
--     and returns its photo address. A function is needed because the read
--     rule hides deleted posts, which stops the app marking one deleted
--     itself. The row is kept; existing triggers fix the counts and ratings.
--
--  2. Storage: a signed-in person may delete files in their own folder of
--     "post-photos", so the app can remove a deleted check-in's photo.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
-- ============================================================

CREATE OR REPLACE FUNCTION public.delete_my_post(p_post_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_photo text;
BEGIN
  UPDATE public.posts
     SET is_deleted = true
   WHERE id = p_post_id
     AND user_id = public.current_user_id()
     AND is_deleted = false
  RETURNING photo_url INTO v_photo;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'That check-in was not found, or it is not yours';
  END IF;

  RETURN v_photo;
END;
$$;

REVOKE ALL ON FUNCTION public.delete_my_post(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_my_post(uuid) TO authenticated;

DROP POLICY IF EXISTS "post-photos: owner delete" ON storage.objects;

CREATE POLICY "post-photos: owner delete"
  ON storage.objects FOR DELETE
  TO authenticated
  USING (
    bucket_id = 'post-photos'
    AND (storage.foldername(name))[1] = auth.uid()::text
  );
