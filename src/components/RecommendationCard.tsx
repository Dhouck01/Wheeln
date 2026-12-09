import React from 'react';
import { StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import { SaveButton } from './SaveButton';
import { LOCATION_TYPE_LABELS } from '../constants/locationTypes';
import { RECOMMENDATION_CARD_WIDTH, colors } from '../constants/theme';
import { Recommendation } from '../types';

interface Props {
  place: Recommendation;
  onPress: () => void;
  profileId: string | undefined;
}

// Why this place was picked, in plain words
export function reasonFor(place: Recommendation): string {
  const kind = LOCATION_TYPE_LABELS[place.type].toLowerCase();
  if (place.matches_type && place.matches_state && place.state) {
    return `Another ${kind} in ${place.state}, where you ride`;
  }
  if (place.matches_type) return `You check in at a lot of ${kind} places`;
  if (place.matches_state && place.state) return `In ${place.state}, where you ride`;
  return place.total_checkins >= 3 ? 'Rated highly by the community' : 'Popular with the community';
}

// One card in the Feed's "Places for you" strip
export function RecommendationCard({ place, onPress, profileId }: Props) {
  const where = [place.city, place.state].filter(Boolean).join(', ');
  const count = place.total_checkins;

  return (
    <TouchableOpacity
      style={styles.card}
      onPress={onPress}
      accessibilityLabel={`${place.name}. ${reasonFor(place)}`}
    >
      <View style={styles.typeBadge}>
        <Text style={styles.typeText}>{LOCATION_TYPE_LABELS[place.type]}</Text>
      </View>
      <Text style={styles.name} numberOfLines={2}>
        {place.name}
      </Text>
      {where !== '' && (
        <Text style={styles.where} numberOfLines={1}>
          {where}
        </Text>
      )}
      <Text style={styles.stats}>
        {count === 0 ? (
          'No check-ins yet'
        ) : (
          <>
            <Text style={styles.star}>★ </Text>
            {Number(place.avg_rating).toFixed(1)}
            {'   '}
            {count} check-in{count === 1 ? '' : 's'}
          </>
        )}
      </Text>
      <Text style={styles.reason} numberOfLines={2}>
        {reasonFor(place)}
      </Text>
      <SaveButton locationId={place.id} profileId={profileId} compact />
    </TouchableOpacity>
  );
}

const styles = StyleSheet.create({
  card: {
    width: RECOMMENDATION_CARD_WIDTH,
    backgroundColor: colors.card,
    borderRadius: 12,
    padding: 14,
    marginRight: 10,
  },
  typeBadge: {
    alignSelf: 'flex-start',
    backgroundColor: colors.background,
    borderColor: colors.accent,
    borderWidth: 1,
    borderRadius: 6,
    paddingHorizontal: 6,
    paddingVertical: 2,
    marginBottom: 8,
  },
  typeText: { color: colors.accent, fontSize: 11, fontWeight: '700' },
  name: { color: colors.text, fontSize: 17, fontWeight: '800', minHeight: 44 },
  where: { color: colors.textMuted, fontSize: 13, marginTop: 2 },
  stats: { color: colors.text, fontSize: 13, fontWeight: '600', marginTop: 8 },
  star: { color: colors.accent },
  reason: { color: colors.accent, fontSize: 12, fontWeight: '700', marginTop: 8, minHeight: 32 },
});
