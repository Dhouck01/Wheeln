import { useCallback, useEffect, useRef, useState } from 'react';
import { useFocusEffect } from '@react-navigation/native';
import supabase from '../lib/supabase';
import { useFeedStore } from '../store/feedStore';
import { MIN_PEOPLE_SEARCH_LENGTH } from '../constants/theme';
import { FriendRecord, UserSummary } from '../types';

const PERSON_COLUMNS = 'id, username, display_name, avatar_url';
const FRIEND_COLUMNS =
  'id, status, requester_id, addressee_id, ' +
  `requester:users!requester_id(${PERSON_COLUMNS}), addressee:users!addressee_id(${PERSON_COLUMNS})`;

// Every friend record the signed-in person is part of, with the other person
async function fetchFriendRecords(profileId: string): Promise<FriendRecord[]> {
  const { data, error } = await supabase
    .from('friends')
    .select(FRIEND_COLUMNS)
    .or(`requester_id.eq.${profileId},addressee_id.eq.${profileId}`);
  if (error) throw error;
  return (data ?? [])
    .map((row: any) => {
      const sentByMe = row.requester_id === profileId;
      const person = (sentByMe ? row.addressee : row.requester) as UserSummary | null;
      return person ? { id: row.id, status: row.status, sentByMe, person } : null;
    })
    .filter((r): r is FriendRecord => r !== null)
    .sort((a, b) => a.person.username.localeCompare(b.person.username));
}

export function useFriends(profileId: string | undefined) {
  const requestReload = useFeedStore((s) => s.requestReload);
  const [records, setRecords] = useState<FriendRecord[]>([]);
  const [isLoading, setIsLoading] = useState(true);
  const [busyId, setBusyId] = useState<string | null>(null); // person being changed
  const [error, setError] = useState('');

  const reload = useCallback(async () => {
    if (!profileId) return;
    setError('');
    try {
      setRecords(await fetchFriendRecords(profileId));
    } catch (e: any) {
      setError(e?.message ?? 'Could not load your friends.');
    } finally {
      setIsLoading(false);
    }
  }, [profileId]);

  useEffect(() => {
    reload();
  }, [reload]);

  // Runs one change, then reloads so the screen shows what the database now says
  async function change(personId: string, action: () => Promise<void>) {
    if (busyId) return;
    setBusyId(personId);
    let failed = '';
    try {
      await action();
    } catch (e: any) {
      failed = e?.message ?? 'That did not work. Try again.';
    }
    await reload();
    if (failed) setError(failed);
    setBusyId(null);
  }

  async function removeRecord(recordId: string) {
    const { error: dbError } = await supabase.from('friends').delete().eq('id', recordId);
    if (dbError) throw dbError;
  }

  const sendRequest = (personId: string) =>
    change(personId, async () => {
      if (!profileId) return;
      // An old declined record would block a new request
      const old = records.find((r) => r.person.id === personId && r.status === 'declined');
      if (old) await removeRecord(old.id);
      const { error: dbError } = await supabase
        .from('friends')
        .insert({ requester_id: profileId, addressee_id: personId });
      // 23505 = there is already a record for the two of you; reloading shows it
      if (dbError && dbError.code !== '23505') throw dbError;
    });

  const accept = (record: FriendRecord) =>
    change(record.person.id, async () => {
      const { data, error: dbError } = await supabase
        .from('friends')
        .update({ status: 'accepted' })
        .eq('id', record.id)
        .select('id');
      if (dbError) throw dbError;
      if (!data || data.length === 0) throw new Error('That request is no longer there.');
      requestReload(); // the Friends feed now includes them
    });

  // Decline a request, cancel one you sent, or remove a friend
  const remove = (record: FriendRecord) =>
    change(record.person.id, async () => {
      await removeRecord(record.id);
      if (record.status === 'accepted') requestReload();
    });

  return { records, isLoading, busyId, error, reload, sendRequest, accept, remove };
}

// Find people by username
export function usePeopleSearch(search: string, profileId: string | undefined) {
  const [results, setResults] = useState<UserSummary[]>([]);
  const [isSearching, setIsSearching] = useState(false);
  const [error, setError] = useState('');
  const requestId = useRef(0);

  // Usernames only hold letters, numbers and _ (and _ must be escaped in a filter)
  const cleaned = search.replace(/[^a-zA-Z0-9_]/g, '');
  const isActive = cleaned.length >= MIN_PEOPLE_SEARCH_LENGTH;

  useEffect(() => {
    const myRequest = ++requestId.current;
    setResults([]);
    setError('');
    if (!profileId || !isActive) {
      setIsSearching(false);
      return;
    }
    setIsSearching(true);
    const timer = setTimeout(async () => {
      const { data, error: dbError } = await supabase
        .from('users')
        .select(PERSON_COLUMNS)
        .ilike('username', `%${cleaned.replace(/_/g, '\\_')}%`)
        .neq('id', profileId)
        .order('username', { ascending: true })
        .limit(20);
      if (myRequest !== requestId.current) return;
      if (dbError) setError(dbError.message);
      else setResults((data ?? []) as UserSummary[]);
      setIsSearching(false);
    }, 250);
    return () => clearTimeout(timer);
  }, [cleaned, isActive, profileId]);

  return { results, isActive, isSearching, error };
}

// How many requests are waiting for you. Rechecked each time the screen is shown.
export function useFriendRequestCount(profileId: string | undefined) {
  const [count, setCount] = useState(0);

  useFocusEffect(
    useCallback(() => {
      if (!profileId) return;
      let cancelled = false;
      supabase
        .from('friends')
        .select('id', { count: 'exact', head: true })
        .eq('addressee_id', profileId)
        .eq('status', 'pending')
        .then(({ count: found, error }) => {
          if (!cancelled && !error) setCount(found ?? 0);
        });
      return () => {
        cancelled = true;
      };
    }, [profileId])
  );

  return count;
}
