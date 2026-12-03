import { useCallback, useEffect, useRef, useState } from 'react';
import supabase from '../lib/supabase';
import { useFeedStore } from '../store/feedStore';
import { FEED_PAGE_SIZE } from '../constants/theme';
import { PlaceDetail } from '../types';
import { fetchPostsPage, useDeletePost, useToggleLike } from './useFeed';

const PLACE_COLUMNS =
  'id, name, type, description, address, city, state, website, avg_rating, avg_difficulty, total_checkins';

// Everything the place page needs: the place itself and its check-ins, newest first
export function useLocationDetail(locationId: string, profileId: string | undefined) {
  const { placePosts, setPlacePosts, appendPlacePosts } = useFeedStore();
  const [place, setPlace] = useState<PlaceDetail | null>(null);
  const [isLoading, setIsLoading] = useState(true);
  const [isRefreshing, setIsRefreshing] = useState(false);
  const [isLoadingMore, setIsLoadingMore] = useState(false);
  const [hasMore, setHasMore] = useState(false);
  const [error, setError] = useState('');

  // Each load gets a number; if a newer load starts, older answers are ignored.
  const requestId = useRef(0);

  const load = useCallback(
    async (kind: 'initial' | 'refresh') => {
      if (!profileId) return;
      const myRequest = ++requestId.current;
      setError('');
      if (kind === 'initial') setIsLoading(true);
      else setIsRefreshing(true);
      try {
        const [placeResult, rows] = await Promise.all([
          supabase.from('locations').select(PLACE_COLUMNS).eq('id', locationId).maybeSingle(),
          fetchPostsPage(profileId, 'community', null, locationId),
        ]);
        if (myRequest !== requestId.current) return;
        if (placeResult.error) throw placeResult.error;
        if (!placeResult.data) throw new Error('This place is not available.');
        setPlace(placeResult.data as PlaceDetail);
        setPlacePosts(rows);
        setHasMore(rows.length === FEED_PAGE_SIZE);
      } catch (e: any) {
        if (myRequest !== requestId.current) return;
        setError(e?.message ?? 'Could not load this place.');
      } finally {
        if (myRequest === requestId.current) {
          setIsLoading(false);
          setIsRefreshing(false);
        }
      }
    },
    [locationId, profileId, setPlacePosts]
  );

  useEffect(() => {
    setPlacePosts([]);
    load('initial');
    // Leaving the page empties the list and drops any answer still on its way
    return () => {
      requestId.current++;
      setPlacePosts([]);
    };
  }, [load, setPlacePosts]);

  const loadMore = useCallback(async () => {
    if (!profileId || isLoading || isRefreshing || isLoadingMore || !hasMore) return;
    const current = useFeedStore.getState().placePosts;
    if (current.length === 0) return;
    const myRequest = requestId.current;
    setIsLoadingMore(true);
    try {
      const last = current[current.length - 1].created_at;
      const rows = await fetchPostsPage(profileId, 'community', last, locationId);
      if (myRequest !== requestId.current) return;
      appendPlacePosts(rows);
      setHasMore(rows.length === FEED_PAGE_SIZE);
    } catch (e: any) {
      if (myRequest !== requestId.current) return;
      setError(e?.message ?? 'Could not load more check-ins.');
    } finally {
      setIsLoadingMore(false);
    }
  }, [locationId, profileId, isLoading, isRefreshing, isLoadingMore, hasMore, appendPlacePosts]);

  const refresh = useCallback(() => load('refresh'), [load]);
  const toggleLike = useToggleLike(profileId, setError);
  const deletePost = useDeletePost();

  return {
    place,
    posts: placePosts,
    isLoading,
    isRefreshing,
    isLoadingMore,
    error,
    refresh,
    loadMore,
    toggleLike,
    deletePost,
  };
}
