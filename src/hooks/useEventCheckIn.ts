import { useState } from 'react';
import supabase from '../lib/supabase';
import { useFeedStore } from '../store/feedStore';
import { NewBadge } from '../types';

export interface EventCheckInResult {
  eventName: string;
  badge: NewBadge | null; // null when the event hands out no badge
}

// Checks the signed-in person in to an event. The database decides everything
// (is the event open, is it today, has this person scanned before) and gives
// the badge; this hook only asks and reports back.
export function useEventCheckIn() {
  const [isWorking, setIsWorking] = useState(false);
  const requestReload = useFeedStore((s) => s.requestReload);

  // Returns the result, or an error message to show the person
  async function checkIn(eventId: string): Promise<{ result?: EventCheckInResult; error?: string }> {
    setIsWorking(true);
    try {
      const { data, error } = await supabase.rpc('checkin_to_event', { p_event_id: eventId });
      if (error) return { error: error.message };
      requestReload(); // the Feed reloads so the event post shows at the top
      const answer = data as {
        event_name: string;
        badge: { id: string; name: string; description: string } | null;
      };
      return {
        result: {
          eventName: answer.event_name,
          badge: answer.badge
            ? {
                id: answer.badge.id,
                name: answer.badge.name,
                description: answer.badge.description,
                ladderSlug: null,
                tier: null,
                totalSteps: 0,
              }
            : null,
        },
      };
    } catch (e: any) {
      return { error: e?.message ?? 'Could not check in. Try again.' };
    } finally {
      setIsWorking(false);
    }
  }

  return { checkIn, isWorking };
}
