import React, { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, StyleSheet, Text, TextInput, TouchableOpacity, View } from 'react-native';
import Ionicons from '@expo/vector-icons/Ionicons';
import { AddTrailForm } from './AddTrailForm';
import { RatingInput } from './RatingInput';
import { useCourses } from '../hooks/useCourses';
import {
  MAX_TRAILS_PER_CHECKIN,
  TRAIL_SEARCH_MIN_TRAILS,
  TRAIL_STATS_MIN_RIDES,
  colors,
} from '../constants/theme';
import { Course, TrailRating } from '../types';

interface Props {
  locationId: string;
  selected: TrailRating[];
  onChange: (trails: TrailRating[]) => void;
  disabled?: boolean; // true while the check-in is being posted
}

export function statsLine(course: Course): string {
  if (course.total_checkins < TRAIL_STATS_MIN_RIDES) return 'New';
  return (
    `★ ${Number(course.avg_rating).toFixed(1)} · ` +
    `Difficulty ${Number(course.avg_difficulty).toFixed(1)} · ` +
    `${course.total_checkins} rides`
  );
}

// Optional list of trails at the chosen place. Tick a trail to rate it.
export function TrailPicker({ locationId, selected, onChange, disabled = false }: Props) {
  const { courses, isLoading, error, reload, addCourse, isAdding, addError, setAddError } =
    useCourses(locationId);
  const [showForm, setShowForm] = useState(false);
  const [query, setQuery] = useState('');
  const isFull = selected.length >= MAX_TRAILS_PER_CHECKIN;

  // Adding a trail takes a moment. These let handleAdd see what is ticked now,
  // and do nothing if the place was changed in the meantime.
  const latestSelected = useRef(selected);
  latestSelected.current = selected;
  const isShown = useRef(true);
  useEffect(() => {
    isShown.current = true;
    return () => {
      isShown.current = false;
    };
  }, []);

  // A different place means a fresh search
  useEffect(() => {
    setQuery('');
  }, [locationId]);

  function select(courseId: string) {
    const current = latestSelected.current;
    if (current.length >= MAX_TRAILS_PER_CHECKIN) return;
    if (current.some((t) => t.courseId === courseId)) return;
    onChange([...current, { courseId, stars: 0, difficulty: 0 }]);
  }

  function unselect(courseId: string) {
    onChange(selected.filter((t) => t.courseId !== courseId));
  }

  function rate(courseId: string, change: Partial<TrailRating>) {
    onChange(selected.map((t) => (t.courseId === courseId ? { ...t, ...change } : t)));
  }

  function closeForm() {
    setShowForm(false);
    setAddError('');
  }

  async function handleAdd(name: string) {
    const added = await addCourse(name);
    if (added && isShown.current) {
      select(added.id);
      closeForm();
    }
  }

  if (isLoading) return <ActivityIndicator color={colors.accent} />;

  if (error !== '') {
    return (
      <TouchableOpacity onPress={reload}>
        <Text style={styles.error}>{error} Tap to retry.</Text>
      </TouchableOpacity>
    );
  }

  // The search box only appears for long lists. Trails you have ticked always
  // stay in the list so you never lose one (or its ratings) while searching.
  const showSearch = courses.length > TRAIL_SEARCH_MIN_TRAILS;
  const search = showSearch ? query.trim().toLowerCase() : '';
  const visible =
    search === ''
      ? courses
      : courses.filter(
          (c) =>
            c.name.toLowerCase().includes(search) || selected.some((t) => t.courseId === c.id)
        );
  const noMatch = search !== '' && !visible.some((c) => c.name.toLowerCase().includes(search));

  return (
    <View pointerEvents={disabled ? 'none' : 'auto'}>
      {courses.length === 0 && <Text style={styles.empty}>No trails listed here yet.</Text>}

      {showSearch && (
        <View style={styles.searchBox}>
          <Ionicons name="search" size={18} color={colors.inactive} />
          <TextInput
            style={styles.searchInput}
            placeholder="Search trails"
            placeholderTextColor={colors.inactive}
            value={query}
            onChangeText={setQuery}
            autoCorrect={false}
            autoCapitalize="none"
            returnKeyType="search"
            accessibilityLabel="Search trails"
          />
          {query !== '' && (
            <TouchableOpacity onPress={() => setQuery('')} accessibilityLabel="Clear search">
              <Ionicons name="close-circle" size={20} color={colors.inactive} />
            </TouchableOpacity>
          )}
        </View>
      )}

      {noMatch && <Text style={styles.empty}>No trail matches "{query.trim()}".</Text>}

      {visible.map((course) => {
        const picked = selected.find((t) => t.courseId === course.id);
        return (
          <View key={course.id} style={[styles.row, picked && styles.rowPicked]}>
            <TouchableOpacity
              style={styles.rowTop}
              onPress={() => (picked ? unselect(course.id) : select(course.id))}
              accessibilityRole="checkbox"
              accessibilityState={{ checked: !!picked }}
              accessibilityLabel={course.name}
            >
              <Ionicons
                name={picked ? 'checkbox' : 'square-outline'}
                size={24}
                color={picked ? colors.accent : colors.inactive}
              />
              <View style={styles.rowText}>
                <Text style={styles.name}>{course.name}</Text>
                <Text style={styles.stats}>{statsLine(course)}</Text>
                {course.status === 'pending' && (
                  <Text style={styles.pending}>Waiting for approval</Text>
                )}
              </View>
            </TouchableOpacity>

            {picked && (
              <View style={styles.ratings}>
                <RatingInput
                  compact
                  label="Stars"
                  value={picked.stars}
                  onChange={(stars) => rate(course.id, { stars })}
                />
                <RatingInput
                  compact
                  label="Difficulty"
                  value={picked.difficulty}
                  onChange={(difficulty) => rate(course.id, { difficulty })}
                />
              </View>
            )}
          </View>
        );
      })}

      {isFull && (
        <Text style={styles.empty}>
          That is the most trails one check-in can hold ({MAX_TRAILS_PER_CHECKIN}).
        </Text>
      )}

      {showForm ? (
        <AddTrailForm
          courses={courses}
          initialName={showSearch ? query.trim() : ''}
          isAdding={isAdding}
          error={addError}
          onType={() => setAddError('')}
          onAdd={handleAdd}
          onPickExisting={(course) => {
            select(course.id);
            closeForm();
          }}
          onCancel={closeForm}
        />
      ) : (
        !isFull && (
          <TouchableOpacity onPress={() => setShowForm(true)}>
            <Text style={styles.addLink}>Can't find your trail? Add it</Text>
          </TouchableOpacity>
        )
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  row: {
    backgroundColor: colors.card,
    borderColor: colors.card,
    borderWidth: 1,
    borderRadius: 10,
    paddingHorizontal: 12,
    paddingVertical: 10,
    marginBottom: 6,
  },
  rowPicked: { borderColor: colors.accent },
  rowTop: { flexDirection: 'row', alignItems: 'center' },
  rowText: { flex: 1, marginLeft: 10 },
  name: { color: colors.text, fontSize: 16, fontWeight: '700' },
  stats: { color: colors.textMuted, fontSize: 12, marginTop: 2 },
  pending: { color: colors.accent, fontSize: 12, fontWeight: '700', marginTop: 2 },
  ratings: { marginTop: 6, marginLeft: 34 },
  empty: { color: colors.textMuted, fontSize: 14, marginBottom: 6 },
  searchBox: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: colors.card,
    borderColor: colors.border,
    borderWidth: 1,
    borderRadius: 10,
    paddingHorizontal: 12,
    marginBottom: 8,
  },
  searchInput: { flex: 1, color: colors.text, fontSize: 16, paddingVertical: 10, marginLeft: 8 },
  error: { color: colors.error, fontSize: 14 },
  addLink: { color: colors.accent, fontSize: 14, fontWeight: '700', paddingVertical: 8 },
});
