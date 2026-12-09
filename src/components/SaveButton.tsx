import React from 'react';
import { Alert, StyleSheet, Text, TouchableOpacity } from 'react-native';
import { useSavedPlaces } from '../hooks/useSavedPlaces';
import { colors } from '../constants/theme';

interface Props {
  locationId: string;
  profileId: string | undefined;
  compact?: boolean; // smaller, for cards
}

// "I want to go!" button. Tap again to remove the place from your list.
export function SaveButton({ locationId, profileId, compact = false }: Props) {
  const { isSaved, toggle } = useSavedPlaces(profileId);
  const saved = isSaved(locationId);

  async function handlePress() {
    const message = await toggle(locationId);
    if (message !== '') Alert.alert('Could not update your list', message);
  }

  return (
    <TouchableOpacity
      style={[styles.button, compact && styles.compact, saved && styles.saved]}
      onPress={handlePress}
      accessibilityLabel={saved ? 'Saved. Tap to remove from your list' : 'I want to go'}
    >
      <Text style={[styles.text, compact && styles.compactText, saved && styles.savedText]}>
        {saved ? 'Saved ✓' : 'I want to go!'}
      </Text>
    </TouchableOpacity>
  );
}

const styles = StyleSheet.create({
  button: {
    alignSelf: 'flex-start',
    borderColor: colors.accent,
    borderWidth: 1,
    borderRadius: 8,
    paddingHorizontal: 14,
    paddingVertical: 9,
    marginTop: 12,
  },
  compact: { paddingHorizontal: 10, paddingVertical: 6, marginTop: 4 },
  saved: { backgroundColor: colors.accent },
  text: { color: colors.accent, fontSize: 14, fontWeight: '800' },
  compactText: { fontSize: 12 },
  savedText: { color: colors.text },
});
