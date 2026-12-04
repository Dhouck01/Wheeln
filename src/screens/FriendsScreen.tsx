import React, { useState } from 'react';
import {
  ActivityIndicator,
  Alert,
  RefreshControl,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
  View,
} from 'react-native';
import { PersonAction, PersonRow } from '../components/PersonRow';
import { confirmBlock } from '../components/confirmBlock';
import { useBlockPerson } from '../hooks/useBlocks';
import { useFriends, usePeopleSearch } from '../hooks/useFriends';
import { useOpenProfile } from '../hooks/useOpenProfile';
import { useProfile } from '../hooks/useProfile';
import { colors } from '../constants/theme';
import { FriendRecord, UserSummary } from '../types';

export function FriendsScreen() {
  const { profile, error: profileError } = useProfile();
  const { records, isLoading, busyId, error, reload, sendRequest, accept, remove } = useFriends(
    profile?.id
  );
  const [search, setSearch] = useState('');
  const people = usePeopleSearch(search, profile?.id);
  const [isRefreshing, setIsRefreshing] = useState(false);
  const blockPerson = useBlockPerson(profile?.id);
  const { openPerson } = useOpenProfile();

  function askToBlock(person: UserSummary) {
    confirmBlock(person.username, async () => {
      if (!(await blockPerson(person.id))) return;
      people.hide(person.id);
      await reload(); // the database has removed any friendship or request
    });
  }

  async function handleRefresh() {
    setIsRefreshing(true);
    await reload();
    setIsRefreshing(false);
  }

  const received = records.filter((r) => r.status === 'pending' && !r.sentByMe);
  const friends = records.filter((r) => r.status === 'accepted');
  const sent = records.filter((r) => r.status === 'pending' && r.sentByMe);
  const shownError = profileError || error || people.error;

  function confirmRemove(record: FriendRecord) {
    Alert.alert('Remove friend?', `Remove @${record.person.username} from your friends?`, [
      { text: 'Keep', style: 'cancel' },
      { text: 'Remove', style: 'destructive', onPress: () => remove(record) },
    ]);
  }

  function requestActions(record: FriendRecord): PersonAction[] {
    return [
      { label: 'Accept', onPress: () => accept(record) },
      { label: 'Decline', onPress: () => remove(record), quiet: true },
    ];
  }

  // What to offer for someone found by search, given how you know them already
  function searchRow(person: UserSummary) {
    const record = records.find((r) => r.person.id === person.id && r.status !== 'declined');
    let actions: PersonAction[] = [];
    let note: string | undefined;
    if (!record) actions = [{ label: 'Add', onPress: () => sendRequest(person.id) }];
    else if (record.status === 'accepted') note = 'Friends';
    else if (record.sentByMe) note = 'Requested';
    else actions = requestActions(record);
    return (
      <PersonRow
        key={person.id}
        person={person}
        actions={actions}
        note={note}
        busy={busyId === person.id}
        onMore={() => askToBlock(person)}
        onOpen={() => openPerson(person.id)}
      />
    );
  }

  function recordRow(record: FriendRecord, actions: PersonAction[]) {
    return (
      <PersonRow
        key={record.id}
        person={record.person}
        actions={actions}
        busy={busyId === record.person.id}
        onMore={() => askToBlock(record.person)}
        onOpen={() => openPerson(record.person.id)}
      />
    );
  }

  return (
    <ScrollView
      style={styles.screen}
      contentContainerStyle={styles.content}
      keyboardShouldPersistTaps="handled"
      keyboardDismissMode="on-drag"
      refreshControl={
        <RefreshControl
          refreshing={isRefreshing}
          onRefresh={handleRefresh}
          tintColor={colors.accent}
          colors={[colors.accent]}
        />
      }
    >
      <TextInput
        style={styles.input}
        placeholder="Find people by username"
        placeholderTextColor={colors.inactive}
        value={search}
        onChangeText={setSearch}
        autoCorrect={false}
        autoCapitalize="none"
        clearButtonMode="while-editing"
      />

      {shownError !== '' && (
        <TouchableOpacity onPress={reload}>
          <Text style={styles.error}>{shownError} Tap to retry.</Text>
        </TouchableOpacity>
      )}

      {isLoading ? (
        <ActivityIndicator size="large" color={colors.accent} style={styles.spinner} />
      ) : (
        <>
          {people.isActive && (
            <View>
              <Text style={styles.heading}>Search results</Text>
              {people.isSearching ? (
                <ActivityIndicator color={colors.accent} />
              ) : people.results.length === 0 ? (
                <Text style={styles.empty}>No usernames match.</Text>
              ) : (
                people.results.map(searchRow)
              )}
            </View>
          )}

          {received.length > 0 && (
            <View>
              <Text style={styles.heading}>Requests for you</Text>
              {received.map((r) => recordRow(r, requestActions(r)))}
            </View>
          )}

          <Text style={styles.heading}>Your friends</Text>
          {friends.length === 0 ? (
            <Text style={styles.empty}>No friends yet. Search for a username above.</Text>
          ) : (
            friends.map((r) =>
              recordRow(r, [{ label: 'Remove', onPress: () => confirmRemove(r), quiet: true }])
            )
          )}

          {sent.length > 0 && (
            <View>
              <Text style={styles.heading}>Requests you sent</Text>
              {sent.map((r) =>
                recordRow(r, [{ label: 'Cancel', onPress: () => remove(r), quiet: true }])
              )}
            </View>
          )}
        </>
      )}
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  content: { padding: 12, paddingBottom: 32 },
  input: {
    backgroundColor: colors.card,
    borderColor: colors.border,
    borderWidth: 1,
    borderRadius: 10,
    color: colors.text,
    fontSize: 16,
    paddingHorizontal: 14,
    paddingVertical: 12,
  },
  heading: { color: colors.text, fontSize: 16, fontWeight: '800', marginTop: 20, marginBottom: 8 },
  empty: { color: colors.textMuted, fontSize: 14 },
  error: { color: colors.error, fontSize: 14, textAlign: 'center', paddingTop: 12 },
  spinner: { marginTop: 48 },
});
