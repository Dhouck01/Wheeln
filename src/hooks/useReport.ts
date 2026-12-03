import { useState } from 'react';
import supabase from '../lib/supabase';
import { ReportReason, ReportTarget } from '../types';

// Sends a report about someone's check-in or comment
export function useReport(profileId: string | undefined) {
  const [isSending, setIsSending] = useState(false);
  const [error, setError] = useState('');

  // Returns true if the report was saved
  async function send(target: ReportTarget, reason: ReportReason, note: string): Promise<boolean> {
    if (isSending || !profileId) return false;
    setIsSending(true);
    setError('');
    try {
      const { error: dbError } = await supabase.from('content_reports').insert({
        reporter_user_id: profileId,
        post_id: target.type === 'post' ? target.id : null,
        comment_id: target.type === 'comment' ? target.id : null,
        reason,
        note: note.trim() === '' ? null : note.trim(),
      });
      // 23505 = already reported, which is as good as sent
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
