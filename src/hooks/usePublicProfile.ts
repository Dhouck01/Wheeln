import { useCallback, useEffect, useRef, useState } from 'react';
import supabase from '../lib/supabase';
import { useFeedStore } from '../store/feedStore';
import { FEED_PAGE_SIZE } from '../constants/theme';
import { PersonBadges, PublicProfile } from '../types';
import { fetchPostsPage, useToggleLike } from './useFeed';

// Never ask for '*' on `users`: the private columns are refused
const PROFILE_COLUMNS = 'id, username, display_name, avatar_url, bio, total_checkins, created_at';

type Status = 'loading' | 'ready' | 'unavailable' | 'error';

// What a person has earned: their best step on each ladder, plus one-off badges
async function fetchPersonBadges(userId: string): Promise<PersonBadges> {
  const [ladderRes, defRes, earnedRes] = await Promise.all([
    supabase.from('badge_ladders').select('id, slug, name, sort_order').order('sort_order'),
    supabase.from('badge_definitions').select('id, name, tier, ladder_id'),
    supabase.from('user_badges').select('badge_id').eq('user_id', userId),
  ]);
  const failure = ladderRes.error ?? defRes.error ?? earnedRes.error;
  if (failure) throw failure;

  const defs = (defRes.data ?? []) as { id: string; name: string; tier: number | null; ladder_id: string | null }[];
  const earnedIds = new Set(((earnedRes.data ?? []) as { badge_id: string }[]).map((e) => e.badge_id));

  const ladders = ((ladderRes.data ?? []) as { id: string; slug: string; name: string }[])
    .map((ladder) => {
      const steps = defs.filter((d) => d.ladder_id === ladder.id && d.tier !== null);
      const held = steps.filter((d) => earnedIds.has(d.id));
      if (held.length === 0) return null;
      const best = held.reduce((a, b) => ((b.tier as number) > (a.tier as number) ? b : a));
      return {
        ladderSlug: ladder.slug,
        ladderName: ladder.name,
        tier: best.tier as number,
        totalSteps: steps.length,
        stepName: best.name,
      };
    })
    .filter((l): l is NonNullable<typeof l> => l !== null);

  const special = defs
    .filter((d) => d.ladder_id === null && earnedIds.has(d.id))
    .map((d) => d.name)
    .sort((a, b) => a.localeCompare(b));

  return { ladders, special, total: earnedIds.size };
}

// Another person's profile page: who they are, their badges and their check-ins
export function usePublicProfile(userId: string, profileId: string | undefined) {
  const { personPosts, setPersonPosts, appendPersonPosts } = useFeedStore();
  const [status, setStatus] = useState<Status>('loading');
  const [person, setPerson] = useState<PublicProfile | null>(null);
  const [badges, setBadges] = useState<PersonBadges | null>(null);
  const [isRefreshing, setIsRefreshing] = useState(false);
  const [isLoadingMore, setIsLoadingMore] = useState(false);
  const [hasMore, setHasMore] = useState(false);
  const [error, setError] = useState('');

  // Each load gets a number; if a newer load starts, older answers are ignored
  const requestId = useRef(0);

  const load = useCallback(
    async (kind: 'initial' | 'refresh') => {
      if (!profileId) return;
      const myRequest = ++requestId.current;
      setError('');
      if (kind === 'initial') setStatus('loading');
      else setIsRefreshing(true);
      try {
        // A block in either direction hides the person completely
        const { data: blocked, error: blockError } = await supabase.rpc('blocked_with', {
          p_user_id: userId,
        });
        if (blockError) throw blockError;
        if (myRequest !== requestId.current) return;
        if (blocked === true) {
          setPerson(null);
          setPersonPosts([]);
          setStatus('unavailable');
          return;
        }

        const [personRes, personBadges, rows] = await Promise.all([
          supabase.from('users').select(PROFILE_COLUMNS).eq('id', userId).maybeSingle(),
          fetchPersonBadges(userId),
          fetchPostsPage(profileId, 'community', null, undefined, userId),
        ]);
        if (myRequest !== requestId.current) return;
        if (personRes.error) throw personRes.error;
        if (!personRes.data) {
          setStatus('unavailable');
          return;
        }
        setPerson(personRes.data as PublicProfile);
        setBadges(personBadges);
        setPersonPosts(rows);
        setHasMore(rows.length === FEED_PAGE_SIZE);
        setStatus('ready');
      } catch (e: any) {
        if (myRequest !== requestId.current) return;
        setError(e?.message ?? 'Could not load this profile.');
        setStatus((s) => (s === 'ready' ? s : 'error'));
      } finally {
        if (myRequest === requestId.current) setIsRefreshing(false);
      }
    },
    [userId, profileId, setPersonPosts]
  );

  useEffect(() => {
    setPersonPosts([]);
    load('initial');
    // Leaving the page empties the list and drops any answer still on its way
    return () => {
      requestId.current++;
      setPersonPosts([]);
    };
  }, [load, setPersonPosts]);

  const loadMore = useCallback(async () => {
    if (!profileId || status !== 'ready' || isRefreshing || isLoadingMore || !hasMore) return;
    const current = useFeedStore.getState().personPosts;
    if (current.length === 0) return;
    const myRequest = requestId.current;
    setIsLoadingMore(true);
    try {
      const last = current[current.length - 1].created_at;
      const rows = await fetchPostsPage(profileId, 'community', last, undefined, userId);
      if (myRequest !== requestId.current) return;
      appendPersonPosts(rows);
      setHasMore(rows.length === FEED_PAGE_SIZE);
    } catch (e: any) {
      if (myRequest !== requestId.current) return;
      setError(e?.message ?? 'Could not load more check-ins.');
    } finally {
      setIsLoadingMore(false);
    }
  }, [userId, profileId, status, isRefreshing, isLoadingMore, hasMore, appendPersonPosts]);

  const refresh = useCallback(() => load('refresh'), [load]);
  const toggleLike = useToggleLike(profileId, setError);

  return {
    status,
    person,
    badges,
    posts: personPosts,
    isRefreshing,
    isLoadingMore,
    error,
    refresh,
    loadMore,
    toggleLike,
    // After blocking them from this page
    markUnavailable: () => {
      setPerson(null);
      setStatus('unavailable');
    },
  };
}
