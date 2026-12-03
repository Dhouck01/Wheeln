import { useState } from 'react';
import { Alert } from 'react-native';
import supabase from '../lib/supabase';
import { useAuthStore } from '../store/authStore';

const PHOTO_BUCKET = 'post-photos';
const PHOTOS_PER_PASS = 100;

// Removes every file in your own photo folder (check-in and profile photos)
async function removeMyPhotos(authId: string) {
  const bucket = supabase.storage.from(PHOTO_BUCKET);
  for (;;) {
    const { data: files, error } = await bucket.list(authId, { limit: PHOTOS_PER_PASS });
    if (error) throw error;
    if (!files || files.length === 0) return;
    const { data: removed, error: removeError } = await bucket.remove(
      files.map((f) => `${authId}/${f.name}`)
    );
    if (removeError) throw removeError;
    // Nothing removed would mean going round forever
    if (!removed || removed.length === 0) throw new Error('Your photos could not be removed.');
  }
}

// Permanently deletes the signed-in account. Success ends on the sign-in screen.
export function useDeleteAccount() {
  const authId = useAuthStore((s) => s.user?.id);
  const clearAuth = useAuthStore((s) => s.clearAuth);
  const [isDeleting, setIsDeleting] = useState(false);
  const [error, setError] = useState('');

  async function deleteAccount() {
    if (isDeleting || !authId) return;
    setIsDeleting(true);
    setError('');
    try {
      await removeMyPhotos(authId);
      const { error: dbError } = await supabase.rpc('delete_my_account');
      if (dbError) throw dbError;
    } catch (e: any) {
      setError(`${e?.message ?? 'Something went wrong.'} Your account was not deleted. Try again.`);
      setIsDeleting(false);
      return;
    }
    // The login no longer exists, so only this phone needs to forget it
    await supabase.auth.signOut({ scope: 'local' }).catch(() => {});
    clearAuth();
    Alert.alert('Account deleted');
  }

  return { deleteAccount, isDeleting, error };
}
