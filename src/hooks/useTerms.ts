import { useCallback, useEffect, useState } from 'react';
import supabase from '../lib/supabase';
import { useAuthStore } from '../store/authStore';
import { TERMS_VERSION } from '../constants/legal';

// Has the signed-in person agreed to the current terms?
export function useTerms() {
  const authId = useAuthStore((s) => s.user?.id);
  // The answer is kept with who it is for, so switching accounts never reuses it
  const [answer, setAnswer] = useState<{ authId: string; accepted: boolean } | null>(null);
  const [isSaving, setIsSaving] = useState(false);
  const [error, setError] = useState('');

  const check = useCallback(async () => {
    if (!authId) {
      setAnswer(null);
      return;
    }
    setError('');
    // The read rule only returns your own rows
    const { data, error: dbError } = await supabase
      .from('terms_acceptances')
      .select('version')
      .eq('version', TERMS_VERSION);
    if (dbError) setError(dbError.message);
    else setAnswer({ authId, accepted: (data ?? []).length > 0 });
  }, [authId]);

  useEffect(() => {
    check();
  }, [check]);

  async function accept() {
    if (!authId || isSaving) return;
    setIsSaving(true);
    setError('');
    try {
      const { data: profile, error: profileError } = await supabase
        .from('users')
        .select('id')
        .eq('auth_id', authId)
        .maybeSingle();
      if (profileError) throw profileError;
      if (!profile) throw new Error('Your profile was not found.');
      const { error: dbError } = await supabase
        .from('terms_acceptances')
        .insert({ user_id: profile.id, version: TERMS_VERSION });
      // 23505 = already recorded
      if (dbError && dbError.code !== '23505') throw dbError;
      setAnswer({ authId, accepted: true });
    } catch (e: any) {
      setError(e?.message ?? 'Could not save. Try again.');
    } finally {
      setIsSaving(false);
    }
  }

  // null = not known yet
  const accepted = answer && answer.authId === authId ? answer.accepted : null;

  return { accepted, accept, check, isSaving, error };
}
