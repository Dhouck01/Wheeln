-- ============================================================
--  WHEELN — Refuse text containing blocked words
--
--  * blocked_words: your list. The app cannot read or change it.
--  * Check-in messages, comments, usernames, display names, bios, trail
--    names and place names and descriptions are checked when an app user
--    saves them. What you do in the SQL editor is not checked.
--  * Whole words only, ignoring capitals, including a plural "s" or "es".
--    Underscores count as spaces.
--  * username_status(): lets sign-up check a username before making a login.
--
--  Safe to re-run. Paste into the Supabase SQL editor and run once.
--
--  Add a word:     INSERT INTO public.blocked_words (word) VALUES ('...');
--  Remove a word:  DELETE FROM public.blocked_words WHERE word = '...';
-- ============================================================

CREATE TABLE IF NOT EXISTS public.blocked_words (
  word text PRIMARY KEY CHECK (word ~ '^[a-z0-9]+( [a-z0-9]+)*$')
);

-- RLS on with no rules: only you (and the functions below) can see it
ALTER TABLE public.blocked_words ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.contains_blocked_word(p_text text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.blocked_words w
     WHERE replace(lower(p_text), '_', ' ') ~ ('\y' || w.word || '(s|es)?\y'))
$$;

-- Used by the triggers below. The trigger arguments name the columns to check.
CREATE OR REPLACE FUNCTION public.guard_blocked_words()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
  v_column text;
  v_new    text;
BEGIN
  IF current_user IN ('authenticated', 'anon') THEN
    FOREACH v_column IN ARRAY TG_ARGV LOOP
      v_new := to_jsonb(NEW) ->> v_column;
      -- On an edit, only text that actually changed is checked
      IF TG_OP = 'UPDATE' THEN
        CONTINUE WHEN v_new IS NOT DISTINCT FROM (to_jsonb(OLD) ->> v_column);
      END IF;
      IF public.contains_blocked_word(v_new) THEN
        RAISE EXCEPTION 'That contains words that are not allowed';
      END IF;
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_blocked_words_posts     ON public.posts;
DROP TRIGGER IF EXISTS trg_blocked_words_comments  ON public.comments;
DROP TRIGGER IF EXISTS trg_blocked_words_users     ON public.users;
DROP TRIGGER IF EXISTS trg_blocked_words_courses   ON public.courses;
DROP TRIGGER IF EXISTS trg_blocked_words_locations ON public.locations;

CREATE TRIGGER trg_blocked_words_posts
  BEFORE INSERT OR UPDATE ON public.posts
  FOR EACH ROW EXECUTE FUNCTION public.guard_blocked_words('message');
CREATE TRIGGER trg_blocked_words_comments
  BEFORE INSERT OR UPDATE ON public.comments
  FOR EACH ROW EXECUTE FUNCTION public.guard_blocked_words('message');
CREATE TRIGGER trg_blocked_words_users
  BEFORE INSERT OR UPDATE ON public.users
  FOR EACH ROW EXECUTE FUNCTION public.guard_blocked_words('username', 'display_name', 'bio');
CREATE TRIGGER trg_blocked_words_courses
  BEFORE INSERT OR UPDATE ON public.courses
  FOR EACH ROW EXECUTE FUNCTION public.guard_blocked_words('name');
CREATE TRIGGER trg_blocked_words_locations
  BEFORE INSERT OR UPDATE ON public.locations
  FOR EACH ROW EXECUTE FUNCTION public.guard_blocked_words('name', 'description');

-- 'ok', 'invalid', 'blocked' or 'taken'. Callable before signing in.
CREATE OR REPLACE FUNCTION public.username_status(p_username text)
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT CASE
    WHEN p_username IS NULL OR p_username !~ '^[a-zA-Z0-9_]{3,30}$' THEN 'invalid'
    WHEN public.contains_blocked_word(p_username) THEN 'blocked'
    WHEN EXISTS (SELECT 1 FROM public.users u WHERE u.username = p_username) THEN 'taken'
    ELSE 'ok'
  END
$$;

GRANT EXECUTE ON FUNCTION public.contains_blocked_word(text), public.username_status(text)
  TO anon, authenticated;
