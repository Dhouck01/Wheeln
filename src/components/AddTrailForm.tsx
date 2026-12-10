import React, { useState } from 'react';
import { ActivityIndicator, StyleSheet, Text, TextInput, TouchableOpacity, View } from 'react-native';
import { findSimilarTrails, tidyTrailName } from '../hooks/useCourses';
import { MAX_TRAIL_NAME_LENGTH, MIN_TRAIL_NAME_LENGTH, colors } from '../constants/theme';
import { Course } from '../types';

interface Props {
  courses: Course[]; // trails already listed at this place
  initialName?: string; // pre-filled name (what was typed in the search box)
  isAdding: boolean;
  error: string;
  onType: () => void; // clears an old error
  onAdd: (name: string) => void;
  onPickExisting: (course: Course) => void;
  onCancel: () => void;
}

// "Add it" form: a name box, the naming rules and hints about similar trails
export function AddTrailForm({
  courses,
  initialName = '',
  isAdding,
  error,
  onType,
  onAdd,
  onPickExisting,
  onCancel,
}: Props) {
  const [name, setName] = useState(initialName);
  const tidy = tidyTrailName(name);
  const similar = findSimilarTrails(name, courses);
  const isTaken = courses.some((c) => c.name.toLowerCase() === tidy.toLowerCase());
  const canAdd = tidy.length >= MIN_TRAIL_NAME_LENGTH && !isTaken && !isAdding;

  return (
    <View style={styles.box}>
      <Text style={styles.title}>Add a trail</Text>
      <Text style={styles.rules}>
        Use the name on the trail sign. No ratings, emojis or extra words like 'best'.
      </Text>
      <TextInput
        style={styles.input}
        placeholder="Trail name"
        placeholderTextColor={colors.inactive}
        value={name}
        onChangeText={(text) => {
          setName(text);
          onType();
        }}
        maxLength={MAX_TRAIL_NAME_LENGTH}
        autoCorrect={false}
        autoCapitalize="words"
      />

      {similar.length > 0 && (
        <View style={styles.similar}>
          <Text style={styles.similarTitle}>Already listed? Tap to pick it:</Text>
          {similar.slice(0, 5).map((course) => (
            <TouchableOpacity key={course.id} onPress={() => onPickExisting(course)}>
              <Text style={styles.similarName}>{course.name}</Text>
            </TouchableOpacity>
          ))}
        </View>
      )}

      {error !== '' && <Text style={styles.error}>{error}</Text>}

      <View style={styles.buttons}>
        <TouchableOpacity onPress={onCancel} disabled={isAdding}>
          <Text style={styles.cancel}>Cancel</Text>
        </TouchableOpacity>
        <TouchableOpacity
          style={[styles.add, !canAdd && styles.addDisabled]}
          onPress={() => onAdd(tidy)}
          disabled={!canAdd}
        >
          {isAdding ? (
            <ActivityIndicator color={colors.text} />
          ) : (
            <Text style={styles.addText}>Add Trail</Text>
          )}
        </TouchableOpacity>
      </View>
    </View>
  );
}

const styles = StyleSheet.create({
  box: {
    backgroundColor: colors.card,
    borderColor: colors.border,
    borderWidth: 1,
    borderRadius: 10,
    padding: 14,
    marginTop: 4,
  },
  title: { color: colors.text, fontSize: 15, fontWeight: '800' },
  rules: { color: colors.textMuted, fontSize: 12, marginTop: 4, marginBottom: 10 },
  input: {
    backgroundColor: colors.background,
    borderColor: colors.border,
    borderWidth: 1,
    borderRadius: 8,
    color: colors.text,
    fontSize: 16,
    paddingHorizontal: 12,
    paddingVertical: 10,
  },
  similar: { marginTop: 10 },
  similarTitle: { color: colors.textMuted, fontSize: 12 },
  similarName: { color: colors.accent, fontSize: 15, fontWeight: '700', paddingVertical: 6 },
  error: { color: colors.error, fontSize: 13, marginTop: 8 },
  buttons: { flexDirection: 'row', justifyContent: 'flex-end', alignItems: 'center', marginTop: 12 },
  cancel: { color: colors.textMuted, fontSize: 14, fontWeight: '700', marginRight: 20 },
  add: {
    backgroundColor: colors.accent,
    borderRadius: 8,
    paddingHorizontal: 18,
    paddingVertical: 10,
    minWidth: 110,
    alignItems: 'center',
  },
  addDisabled: { opacity: 0.4 },
  addText: { color: colors.text, fontSize: 14, fontWeight: '800' },
});
