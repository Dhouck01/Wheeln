import { useEffect, useState } from 'react';
import supabase from '../lib/supabase';
import { LocationType } from '../types';

export interface PlaceSuggestion {
  name: string;
  type: LocationType;
  state: string;
  city: string;
  website: string;
  note: string;
}

export interface SimilarPlace {
  id: string;
  name: string;
  city: string | null;
  state: string | null;
}

// Sends a new place for review. It stays hidden until the owner approves it.
export function useSuggestPlace() {
  const [isSending, setIsSending] = useState(false);
  const [error, setError] = useState('');

  // Returns true if it was saved
  async function submit(s: PlaceSuggestion): Promise<boolean> {
    if (isSending) return false;
    setIsSending(true);
    setError('');
    try {
      const { error: dbError } = await supabase.rpc('suggest_place', {
        p_name: s.name,
        p_type: s.type,
        p_state: s.state,
        p_city: s.city,
        p_website: s.website,
        p_note: s.note,
      });
      if (dbError) throw dbError;
      return true;
    } catch (e: any) {
      setError(e?.message ?? 'Could not send your suggestion.');
      return false;
    } finally {
      setIsSending(false);
    }
  }

  return { submit, isSending, error };
}

// Existing places in the state whose name looks similar, so people spot duplicates
export function useSimilarPlaces(name: string, state: string | null) {
  const [places, setPlaces] = useState<SimilarPlace[]>([]);

  useEffect(() => {
    // Strip characters that have a special meaning in the search filter
    const cleaned = name.trim().replace(/[%_,()\\]/g, ' ').trim();
    if (cleaned.length < 3 || !state) {
      setPlaces([]);
      return;
    }
    let cancelled = false;
    const timer = setTimeout(() => {
      supabase
        .from('locations')
        .select('id, name, city, state')
        .eq('admin_approved', true)
        .eq('state', state)
        .ilike('name', `%${cleaned}%`)
        .order('total_checkins', { ascending: false })
        .limit(5)
        .then(({ data }) => {
          if (!cancelled) setPlaces((data ?? []) as SimilarPlace[]);
        });
    }, 300);
    return () => {
      cancelled = true;
      clearTimeout(timer);
    };
  }, [name, state]);

  return places;
}
