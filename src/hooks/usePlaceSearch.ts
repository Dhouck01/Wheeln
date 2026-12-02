import { useCallback, useEffect, useRef, useState } from 'react';
import supabase from '../lib/supabase';
import { PLACE_SEARCH_PAGE_SIZE, PLACE_TYPE_FILTERS } from '../constants/placeFilters';
import { PlaceResult, PlaceTypeFilter } from '../types';

const RESULT_COLUMNS = 'id, name, type, city, state, avg_rating, total_checkins';

// One page of approved places that match, busiest first, then by name
async function fetchPlaces(
  search: string,
  state: string | null,
  typeFilter: PlaceTypeFilter,
  from: number
): Promise<PlaceResult[]> {
  let query = supabase.from('locations').select(RESULT_COLUMNS).eq('admin_approved', true);

  // Strip characters that have a special meaning in the search filter
  const cleaned = search.trim().replace(/[%_,()\\]/g, ' ');
  if (cleaned !== '') query = query.ilike('name', `%${cleaned}%`);
  if (state) query = query.eq('state', state);
  const types = PLACE_TYPE_FILTERS.find((f) => f.key === typeFilter)?.types;
  if (types) query = query.in('type', types);

  const { data, error } = await query
    .order('total_checkins', { ascending: false })
    .order('name', { ascending: true })
    .order('id', { ascending: true }) // keeps pages steady when names repeat
    .range(from, from + PLACE_SEARCH_PAGE_SIZE - 1);
  if (error) throw error;
  return (data ?? []) as PlaceResult[];
}

export function usePlaceSearch(search: string, state: string | null, typeFilter: PlaceTypeFilter) {
  const [results, setResults] = useState<PlaceResult[]>([]);
  const [isLoading, setIsLoading] = useState(true);
  const [isRefreshing, setIsRefreshing] = useState(false);
  const [isLoadingMore, setIsLoadingMore] = useState(false);
  const [hasMore, setHasMore] = useState(false);
  const [error, setError] = useState('');

  // Each search gets a number; answers to an older search are ignored
  const requestId = useRef(0);

  const loadFirstPage = useCallback(async () => {
    const myRequest = ++requestId.current;
    setError('');
    try {
      const rows = await fetchPlaces(search, state, typeFilter, 0);
      if (myRequest !== requestId.current) return;
      setResults(rows);
      setHasMore(rows.length === PLACE_SEARCH_PAGE_SIZE);
    } catch (e: any) {
      if (myRequest !== requestId.current) return;
      setResults([]);
      setError(e?.message ?? 'Could not search.');
    } finally {
      if (myRequest === requestId.current) {
        setIsLoading(false);
        setIsRefreshing(false);
      }
    }
  }, [search, state, typeFilter]);

  useEffect(() => {
    requestId.current++;
    setIsLoading(true);
    setHasMore(false);
    // Wait a moment after typing stops so we do not ask the database on every key
    const timer = setTimeout(loadFirstPage, 250);
    return () => clearTimeout(timer);
  }, [loadFirstPage]);

  const refresh = useCallback(() => {
    setIsRefreshing(true);
    loadFirstPage();
  }, [loadFirstPage]);

  const loadMore = useCallback(async () => {
    if (!hasMore || isLoading || isRefreshing || isLoadingMore) return;
    const myRequest = requestId.current;
    setIsLoadingMore(true);
    try {
      const rows = await fetchPlaces(search, state, typeFilter, results.length);
      if (myRequest !== requestId.current) return;
      setResults((prev) => {
        const seen = new Set(prev.map((p) => p.id));
        return [...prev, ...rows.filter((p) => !seen.has(p.id))];
      });
      setHasMore(rows.length === PLACE_SEARCH_PAGE_SIZE);
    } catch (e: any) {
      if (myRequest !== requestId.current) return;
      setError(e?.message ?? 'Could not load more places.');
    } finally {
      setIsLoadingMore(false);
    }
  }, [search, state, typeFilter, results.length, hasMore, isLoading, isRefreshing, isLoadingMore]);

  return { results, isLoading, isRefreshing, isLoadingMore, error, refresh, loadMore };
}
