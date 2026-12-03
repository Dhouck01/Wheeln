import { useCallback, useEffect, useState } from 'react';
import { Alert } from 'react-native';
import supabase from '../lib/supabase';
import { useFeedStore } from '../store/feedStore';
import { UserSummary } from '../types';

// Block someone. Their check-ins leave every list. Resolves true if it worked.
export function useBlockPerson(profileId: string | undefined) {
  const removeUserPosts = useFeedStore((s) => s.removeUserPosts);

  return useCallback(
    async (userId: string): Promise<boolean> => {
      if (!profileId) return false;
      const { error } = await supabase
        .from('user_blocks')
        .insert({ blocker_user_id: profileId, blocked_user_id: userId });
      // 23505 = already blocked
      if (error && error.code !== '23505') {
        Alert.alert('Not blocked', error.message);
        return false;
      }
      removeUserPosts(userId);
      return true;
    },
    [profileId, removeUserPosts]
  );
}

// The people you have blocked, with a way to unblock them
export function useBlockedList(profileId: string | undefined) {
  const requestReload = useFeedStore((s) => s.requestReload);
  const [people, setPeople] = useState<UserSummary[]>([]);
  const [isLoading, setIsLoading] = useState(true);
  const [busyId, setBusyId] = useState<string | null>(null);
  const [error, setError] = useState('');

  const reload = useCallback(async () => {
    if (!profileId) return;
    setError('');
    const { data, error: dbError } = await supabase
      .from('user_blocks')
      .select('blocked:users!blocked_user_id(id, username, display_name, avatar_url)')
      .eq('blocker_user_id', profileId)
      .order('created_at', { ascending: false });
    if (dbError) setError(dbError.message);
    else setPeople((data ?? []).map((row: any) => row.blocked).filter(Boolean) as UserSummary[]);
    setIsLoading(false);
  }, [profileId]);

  useEffect(() => {
    reload();
  }, [reload]);

  async function unblock(userId: string) {
    if (busyId || !profileId) return;
    setBusyId(userId);
    setError('');
    const { error: dbError } = await supabase
      .from('user_blocks')
      .delete()
      .eq('blocker_user_id', profileId)
      .eq('blocked_user_id', userId);
    if (dbError) setError(dbError.message);
    else {
      await reload();
      requestReload(); // their check-ins can show again
    }
    setBusyId(null);
  }

  return { people, isLoading, busyId, error, reload, unblock };
}
