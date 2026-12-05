import { useCallback, useRef, useState } from 'react';
import { useFocusEffect } from '@react-navigation/native';
import supabase from '../lib/supabase';
import { Recommendation } from '../types';

// Up to 3 places the signed-in person has not been to. The database picks them
// (my_recommendations); this only asks. A failure just hides the strip, because
// the Feed works fine without it.
export function useRecommendations(profileId: string | undefined) {
  const [places, setPlaces] = useState<Recommendation[]>([]);
  const requestId = useRef(0);

  const reload = useCallback(async () => {
    if (!profileId) return;
    const myRequest = ++requestId.current;
    const { data, error } = await supabase.rpc('my_recommendations');
    if (myRequest !== requestId.current) return;
    setPlaces(error ? [] : ((data ?? []) as Recommendation[]));
  }, [profileId]);

  // Again each time the Feed is shown, so a new check-in changes the picks
  useFocusEffect(
    useCallback(() => {
      reload();
    }, [reload])
  );

  return { places, reload };
}
