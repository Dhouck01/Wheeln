import { useCallback, useEffect, useState } from 'react';
import { AppState } from 'react-native';
import supabase from '../lib/supabase';
import { useAuthStore } from '../store/authStore';
import { SubscriptionStatus } from '../types';

// Asks the database whether the signed-in person is a subscriber (my_subscription)
// and keeps `isPremium` in the auth store up to date. Premium people see no ads.
export function useSubscription() {
  const authId = useAuthStore((s) => s.user?.id);
  const isPremium = useAuthStore((s) => s.isPremium);
  const setIsPremium = useAuthStore((s) => s.setIsPremium);
  const [status, setStatus] = useState<SubscriptionStatus | null>(null);

  const reload = useCallback(async () => {
    if (!authId) return;
    const { data, error } = await supabase.rpc('my_subscription');
    if (error || !data) return; // keep what we had; ads logic just stays as it was
    const row = Array.isArray(data) ? data[0] : data;
    if (!row) return;
    setIsPremium(!!row.is_premium);
    setStatus(row.status as SubscriptionStatus);
  }, [authId, setIsPremium]);

  useEffect(() => {
    reload();
  }, [reload]);

  return { isPremium, status, reload };
}

// Mounted once while signed in: checks again whenever the app comes back to the front
export function useSubscriptionSync() {
  const { reload } = useSubscription();
  useEffect(() => {
    const sub = AppState.addEventListener('change', (state) => {
      if (state === 'active') reload();
    });
    return () => sub.remove();
  }, [reload]);
}
