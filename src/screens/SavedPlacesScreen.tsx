import React from 'react';
import { ActivityIndicator, FlatList, StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import { NativeStackScreenProps } from '@react-navigation/native-stack';
import { PlaceRow } from '../components/PlaceRow';
import { useProfile } from '../hooks/useProfile';
import { useSavedList, useSavedPlaces } from '../hooks/useSavedPlaces';
import { colors } from '../constants/theme';
import { RootStackParamList } from '../types';

type Props = NativeStackScreenProps<RootStackParamList, 'SavedPlaces'>;

// "Places I want to go": the places you saved with the I want to go! button
export function SavedPlacesScreen({ navigation }: Props) {
  const { profile, error: profileError } = useProfile();
  const { places, isLoading, error, reload, dropLocal } = useSavedList(profile?.id);
  const { toggle } = useSavedPlaces(profile?.id);

  async function handleRemove(locationId: string) {
    dropLocal(locationId);
    if ((await toggle(locationId)) !== '') reload(); // not removed, so show it again
  }

  const shownError = profileError || error;

  if (isLoading && shownError === '') {
    return (
      <View style={styles.screen}>
        <ActivityIndicator size="large" color={colors.accent} style={styles.spinner} />
      </View>
    );
  }

  return (
    <View style={styles.screen}>
      {shownError !== '' && (
        <TouchableOpacity onPress={reload}>
          <Text style={styles.error}>{shownError} Tap to retry.</Text>
        </TouchableOpacity>
      )}
      <FlatList
        data={places}
        keyExtractor={(p) => p.id}
        renderItem={({ item }) => (
          <View>
            <PlaceRow
              place={item}
              onPress={() => navigation.navigate('LocationDetail', { locationId: item.id })}
            />
            <TouchableOpacity style={styles.remove} onPress={() => handleRemove(item.id)}>
              <Text style={styles.removeText}>Remove</Text>
            </TouchableOpacity>
          </View>
        )}
        contentContainerStyle={styles.list}
        ListEmptyComponent={
          shownError === '' ? (
            <Text style={styles.empty}>Nothing saved yet. Tap "I want to go!" on a place.</Text>
          ) : undefined
        }
      />
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  list: { paddingTop: 12, paddingBottom: 24, flexGrow: 1 },
  spinner: { marginTop: 48 },
  error: { color: colors.error, fontSize: 14, textAlign: 'center', padding: 16 },
  empty: { color: colors.textMuted, fontSize: 15, textAlign: 'center', marginTop: 48, paddingHorizontal: 24 },
  remove: { alignSelf: 'flex-end', marginRight: 16, marginTop: -4, marginBottom: 10, padding: 4 },
  removeText: { color: colors.textMuted, fontSize: 13, fontWeight: '700' },
});
