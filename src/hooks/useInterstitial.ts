import { useCallback } from 'react';
import supabase from '../lib/supabase';
import { useAuthStore } from '../store/authStore';
import { INTERSTITIAL_EVERY_N_CHECKINS } from '../constants/ads';

// After a check-in is saved: should a full-screen ad show? Free users only,
// after every 5th check-in (counted from the profile's check-in total).
export function useInterstitial(profileId: string | undefined) {
  const isPremium = useAuthStore((s) => s.isPremium);

  const shouldShowAfterCheckIn = useCallback(async (): Promise<boolean> => {
    if (isPremium || !profileId) return false;
    const { data, error } = await supabase
      .from('users')
      .select('total_checkins')
      .eq('id', profileId)
      .maybeSingle();
    if (error || !data) return false; // an ad problem must never get in the way
    const total = Number(data.total_checkins);
    return total > 0 && total % INTERSTITIAL_EVERY_N_CHECKINS === 0;
  }, [isPremium, profileId]);

  return { shouldShowAfterCheckIn };
}
