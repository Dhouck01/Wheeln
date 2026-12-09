import { useCallback, useEffect, useState } from 'react';
import { useFocusEffect } from '@react-navigation/native';
import supabase from '../lib/supabase';
import { useSavedStore } from '../store/savedStore';
import { PlaceResult } from '../types';

let loadingFor: string | null = null; // stops several buttons asking at once

// Places that have been hidden (closed) cannot be read, so the join drops them
async function fetchSavedIds(): Promise<string[]> {
  const { data, error } = await supabase
    .from('saved_places')
    .select('location_id, locations!inner(id)')
    .order('created_at', { ascending: false });
  if (error) throw error;
  return (data ?? []).map((row: any) => row.location_id as string);
}

// Which places the signed-in person saved, plus save / unsave
export function useSavedPlaces(profileId: string | undefined) {
  const ownerId = useSavedStore((s) => s.ownerId);
  const ids = useSavedStore((s) => s.ids);
  const { add, remove } = useSavedStore.getState();

  const reload = useCallback(async () => {
    if (!profileId) return;
    try {
      const list = await fetchSavedIds();
      useSavedStore.getState().setList(profileId, list);
    } catch {
      // The buttons just look unsaved; saving still works
    }
  }, [profileId]);

  // Load once per person, the first time any button needs it
  useEffect(() => {
    if (!profileId || ownerId === profileId || loadingFor === profileId) return;
    loadingFor = profileId;
    reload().finally(() => {
      loadingFor = null;
    });
  }, [profileId, ownerId, reload]);

  // Returns '' on success, or a message to show the person
  async function toggle(locationId: string): Promise<string> {
    if (!profileId) return 'Your profile is still loading.';
    const wasSaved = ids.includes(locationId);
    // Show the change straight away, undo it if the database refuses
    if (wasSaved) remove(locationId);
    else add(locationId);

    const { error } = wasSaved
      ? await supabase
          .from('saved_places')
          .delete()
          .eq('user_id', profileId)
          .eq('location_id', locationId)
      : await supabase.from('saved_places').insert({ user_id: profileId, location_id: locationId });

    // 23505 = already saved, which is what the person wanted
    if (error && error.code !== '23505') {
      if (wasSaved) add(locationId);
      else remove(locationId);
      return error.message || 'Could not update your list.';
    }
    return '';
  }

  const isMine = ownerId === profileId;
  return {
    isSaved: (locationId: string) => isMine && ids.includes(locationId),
    count: isMine ? ids.length : null,
    toggle,
    reload,
  };
}

// The saved places with their details, newest first, for the "Places I want to go" screen
export function useSavedList(profileId: string | undefined) {
  const [places, setPlaces] = useState<PlaceResult[]>([]);
  const [isLoading, setIsLoading] = useState(true);
  const [error, setError] = useState('');

  const reload = useCallback(async () => {
    if (!profileId) return;
    setError('');
    try {
      const { data, error: dbError } = await supabase
        .from('saved_places')
        .select('created_at, locations!inner(id, name, type, city, state, avg_rating, total_checkins)')
        .order('created_at', { ascending: false });
      if (dbError) throw dbError;
      const list = (data ?? []).map((row: any) => row.locations as PlaceResult);
      setPlaces(list);
      useSavedStore.getState().setList(profileId, list.map((p) => p.id));
    } catch (e: any) {
      setError(e?.message ?? 'Could not load your list.');
    } finally {
      setIsLoading(false);
    }
  }, [profileId]);

  // Again each time the screen is shown
  useFocusEffect(
    useCallback(() => {
      reload();
    }, [reload])
  );

  function dropLocal(locationId: string) {
    setPlaces((list) => list.filter((p) => p.id !== locationId));
  }

  return { places, isLoading, error, reload, dropLocal };
}
