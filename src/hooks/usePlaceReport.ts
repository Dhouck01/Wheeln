import { useState } from 'react';
import supabase from '../lib/supabase';
import { PlaceReportReason } from '../types';

// Sends a private report about a place (closed, wrong info, duplicate)
export function usePlaceReport(profileId: string | undefined) {
  const [isSending, setIsSending] = useState(false);
  const [error, setError] = useState('');

  // Returns true if the report was saved
  async function send(locationId: string, reason: PlaceReportReason, note: string): Promise<boolean> {
    if (isSending || !profileId) return false;
    setIsSending(true);
    setError('');
    try {
      const { error: dbError } = await supabase.from('place_reports').insert({
        location_id: locationId,
        reporter_user_id: profileId,
        reason,
        note: note.trim() === '' ? null : note.trim(),
      });
      // 23505 = you already have an open report on this place, which is as good as sent
      if (dbError && dbError.code !== '23505') throw dbError;
      return true;
    } catch (e: any) {
      setError(e?.message ?? 'Could not send your report.');
      return false;
    } finally {
      setIsSending(false);
    }
  }

  return { send, isSending, error };
}
