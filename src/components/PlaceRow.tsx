import React from 'react';
import { StyleSheet, Text, TouchableOpacity } from 'react-native';
import { LOCATION_TYPE_LABELS } from '../constants/locationTypes';
import { colors } from '../constants/theme';
import { PlaceResult } from '../types';

interface Props {
  place: PlaceResult;
  onPress: () => void;
}

// One search result
export function PlaceRow({ place, onPress }: Props) {
  const where = [place.city, place.state].filter(Boolean).join(', ');
  const kind = LOCATION_TYPE_LABELS[place.type];
  const count = place.total_checkins;

  return (
    <TouchableOpacity style={styles.row} onPress={onPress}>
      <Text style={styles.name} numberOfLines={1}>
        {place.name}
      </Text>
      <Text style={styles.detail} numberOfLines={1}>
        {where ? `${kind} · ${where}` : kind}
      </Text>
      {count > 0 && (
        <Text style={styles.stats}>
          ★ {Number(place.avg_rating).toFixed(1)} · {count} check-in{count === 1 ? '' : 's'}
        </Text>
      )}
    </TouchableOpacity>
  );
}

const styles = StyleSheet.create({
  row: {
    backgroundColor: colors.card,
    borderRadius: 10,
    marginHorizontal: 12,
    marginBottom: 6,
    paddingHorizontal: 14,
    paddingVertical: 12,
  },
  name: { color: colors.text, fontSize: 16, fontWeight: '700' },
  detail: { color: colors.accent, fontSize: 12, fontWeight: '700', marginTop: 2 },
  stats: { color: colors.textMuted, fontSize: 12, marginTop: 4 },
});
