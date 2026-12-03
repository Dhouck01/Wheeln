import React from 'react';
import { ActivityIndicator, ScrollView, StyleSheet, Text, TouchableOpacity } from 'react-native';
import { PersonRow } from '../components/PersonRow';
import { useBlockedList } from '../hooks/useBlocks';
import { useProfile } from '../hooks/useProfile';
import { colors } from '../constants/theme';

export function BlockedScreen() {
  const { profile, error: profileError } = useProfile();
  const { people, isLoading, busyId, error, reload, unblock } = useBlockedList(profile?.id);
  const shownError = profileError || error;

  return (
    <ScrollView style={styles.screen} contentContainerStyle={styles.content}>
      {shownError !== '' && (
        <TouchableOpacity onPress={reload}>
          <Text style={styles.error}>{shownError} Tap to retry.</Text>
        </TouchableOpacity>
      )}

      {isLoading ? (
        profileError === '' && (
          <ActivityIndicator size="large" color={colors.accent} style={styles.spinner} />
        )
      ) : people.length === 0 ? (
        shownError === '' && <Text style={styles.empty}>You have not blocked anyone.</Text>
      ) : (
        people.map((person) => (
          <PersonRow
            key={person.id}
            person={person}
            actions={[{ label: 'Unblock', onPress: () => unblock(person.id), quiet: true }]}
            busy={busyId === person.id}
          />
        ))
      )}
    </ScrollView>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  content: { padding: 12, paddingBottom: 32 },
  empty: { color: colors.textMuted, fontSize: 14 },
  error: { color: colors.error, fontSize: 14, textAlign: 'center', paddingBottom: 12 },
  spinner: { marginTop: 48 },
});
