import React, { useState } from 'react';
import {
  ActivityIndicator,
  Alert,
  KeyboardAvoidingView,
  Platform,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
  View,
} from 'react-native';
import { NativeStackScreenProps } from '@react-navigation/native-stack';
import { StatePicker } from '../components/StatePicker';
import { useSimilarPlaces, useSuggestPlace } from '../hooks/useSuggestPlace';
import { US_STATES } from '../constants/placeFilters';
import { LOCATION_TYPE_LABELS } from '../constants/locationTypes';
import {
  MAX_PLACE_CITY_LENGTH,
  MAX_PLACE_NAME_LENGTH,
  MAX_PLACE_NOTE_LENGTH,
  MAX_PLACE_WEBSITE_LENGTH,
  SUGGESTABLE_PLACE_TYPES,
} from '../constants/placeReports';
import { colors } from '../constants/theme';
import { LocationType, RootStackParamList } from '../types';

type Props = NativeStackScreenProps<RootStackParamList, 'SuggestPlace'>;

export function SuggestPlaceScreen({ navigation }: Props) {
  const { submit, isSending, error } = useSuggestPlace();
  const [name, setName] = useState('');
  const [type, setType] = useState<LocationType | null>(null);
  const [state, setState] = useState<string | null>(null);
  const [isPickingState, setIsPickingState] = useState(false);
  const [city, setCity] = useState('');
  const [website, setWebsite] = useState('');
  const [note, setNote] = useState('');
  const similar = useSimilarPlaces(name, state);

  const stateName = US_STATES.find((s) => s.code === state)?.name ?? 'Pick a state';
  const canSend = name.trim().length >= 3 && type !== null && state !== null && !isSending;

  async function handleSend() {
    if (!canSend || !type || !state) return;
    const saved = await submit({
      name: name.trim(),
      type,
      state,
      city: city.trim(),
      website: website.trim(),
      note: note.trim(),
    });
    if (saved) {
      Alert.alert('Thanks!', 'We will review it. Once approved it will show up in search.', [
        { text: 'OK', onPress: () => navigation.goBack() },
      ]);
    }
  }

  return (
    <KeyboardAvoidingView
      style={styles.screen}
      behavior={Platform.OS === 'ios' ? 'padding' : undefined}
      keyboardVerticalOffset={Platform.OS === 'ios' ? 90 : 0}
    >
      <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
        <Text style={styles.intro}>
          Know a track, strip or trail that is not here? Tell us about it. We review every
          suggestion before it appears.
        </Text>

        <Text style={styles.label}>Name</Text>
        <TextInput
          style={styles.input}
          value={name}
          onChangeText={setName}
          placeholder="Name of the place"
          placeholderTextColor={colors.inactive}
          maxLength={MAX_PLACE_NAME_LENGTH}
        />

        <Text style={styles.label}>State</Text>
        <TouchableOpacity style={styles.input} onPress={() => setIsPickingState(true)}>
          <Text style={[styles.stateText, state !== null && styles.stateChosen]}>{stateName} ▾</Text>
        </TouchableOpacity>

        {similar.length > 0 && (
          <View style={styles.similar}>
            <Text style={styles.similarTitle}>Is it one of these? It is already on Wheeln:</Text>
            {similar.map((p) => (
              <Text key={p.id} style={styles.similarRow}>
                {p.name}
                {p.city ? ` · ${p.city}` : ''}
              </Text>
            ))}
          </View>
        )}

        <Text style={styles.label}>What kind of place</Text>
        <View style={styles.types}>
          {SUGGESTABLE_PLACE_TYPES.map((t) => (
            <TouchableOpacity
              key={t}
              style={[styles.type, t === type && styles.typeActive]}
              onPress={() => setType(t)}
            >
              <Text style={[styles.typeText, t === type && styles.typeTextActive]}>
                {LOCATION_TYPE_LABELS[t]}
              </Text>
            </TouchableOpacity>
          ))}
        </View>

        <Text style={styles.label}>Town (optional)</Text>
        <TextInput
          style={styles.input}
          value={city}
          onChangeText={setCity}
          placeholder="Nearest town"
          placeholderTextColor={colors.inactive}
          maxLength={MAX_PLACE_CITY_LENGTH}
        />

        <Text style={styles.label}>Website (optional)</Text>
        <TextInput
          style={styles.input}
          value={website}
          onChangeText={setWebsite}
          placeholder="https://..."
          placeholderTextColor={colors.inactive}
          maxLength={MAX_PLACE_WEBSITE_LENGTH}
          autoCapitalize="none"
          autoCorrect={false}
          keyboardType="url"
        />

        <Text style={styles.label}>Note (optional)</Text>
        <TextInput
          style={[styles.input, styles.noteInput]}
          value={note}
          onChangeText={setNote}
          placeholder="Anything that helps us find it"
          placeholderTextColor={colors.inactive}
          maxLength={MAX_PLACE_NOTE_LENGTH}
          multiline
        />

        {error !== '' && <Text style={styles.error}>{error}</Text>}

        <TouchableOpacity
          style={[styles.send, !canSend && styles.sendDisabled]}
          onPress={handleSend}
          disabled={!canSend}
        >
          {isSending ? (
            <ActivityIndicator color={colors.text} />
          ) : (
            <Text style={styles.sendText}>Send suggestion</Text>
          )}
        </TouchableOpacity>
      </ScrollView>

      <StatePicker
        visible={isPickingState}
        selected={state}
        allowAll={false}
        onSelect={setState}
        onClose={() => setIsPickingState(false)}
      />
    </KeyboardAvoidingView>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  content: { padding: 16, paddingBottom: 40 },
  intro: { color: colors.textMuted, fontSize: 14, lineHeight: 20 },
  label: { color: colors.text, fontSize: 14, fontWeight: '700', marginTop: 16, marginBottom: 6 },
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
  noteInput: { minHeight: 80, textAlignVertical: 'top' },
  stateText: { color: colors.textMuted, fontSize: 16 },
  stateChosen: { color: colors.text },
  similar: {
    backgroundColor: colors.card,
    borderColor: colors.accent,
    borderWidth: 1,
    borderRadius: 10,
    padding: 12,
    marginTop: 10,
  },
  similarTitle: { color: colors.accent, fontSize: 13, fontWeight: '700', marginBottom: 4 },
  similarRow: { color: colors.text, fontSize: 14, paddingVertical: 2 },
  types: { flexDirection: 'row', flexWrap: 'wrap' },
  type: {
    borderColor: colors.border,
    borderWidth: 1,
    borderRadius: 18,
    paddingHorizontal: 12,
    paddingVertical: 8,
    marginRight: 8,
    marginBottom: 8,
  },
  typeActive: { backgroundColor: colors.accent, borderColor: colors.accent },
  typeText: { color: colors.textMuted, fontSize: 13, fontWeight: '700' },
  typeTextActive: { color: colors.text },
  error: { color: colors.error, fontSize: 14, marginTop: 14 },
  send: {
    backgroundColor: colors.accent,
    borderRadius: 10,
    paddingVertical: 14,
    alignItems: 'center',
    marginTop: 20,
  },
  sendDisabled: { opacity: 0.4 },
  sendText: { color: colors.text, fontSize: 16, fontWeight: '800' },
});
