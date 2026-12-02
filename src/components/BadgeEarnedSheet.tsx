import React from 'react';
import { FlatList, Modal, StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import { BadgeIcon } from './BadgeIcon';
import {
  BADGE_COLORS,
  DEFAULT_LADDER_META,
  LADDER_META,
  SPECIAL_BADGE_ICON,
  rankColor,
} from '../constants/badges';
import { colors } from '../constants/theme';
import { NewBadge } from '../types';

interface Props {
  badges: NewBadge[]; // empty = popup closed
  onContinue: () => void;
}

// A panel that slides up after a check-in to show what it earned
export function BadgeEarnedSheet({ badges, onContinue }: Props) {
  return (
    <Modal visible={badges.length > 0} transparent animationType="slide" onRequestClose={onContinue}>
      <View style={styles.overlay}>
        <View style={styles.sheet}>
          <Text style={styles.title}>
            {badges.length === 1 ? 'Badge earned!' : `${badges.length} badges earned!`}
          </Text>

          <FlatList
            style={styles.list}
            data={badges}
            keyExtractor={(b) => b.id}
            renderItem={({ item }) => {
              const meta = item.ladderSlug
                ? LADDER_META[item.ladderSlug] ?? DEFAULT_LADDER_META
                : null;
              return (
                <View style={styles.row}>
                  <BadgeIcon
                    icon={meta ? meta.icon : SPECIAL_BADGE_ICON}
                    color={
                      meta && item.tier !== null
                        ? rankColor(item.tier, item.totalSteps)
                        : BADGE_COLORS.gold
                    }
                    size={52}
                  />
                  <View style={styles.rowBody}>
                    <Text style={styles.name}>{item.name}</Text>
                    <Text style={styles.description}>{item.description}</Text>
                  </View>
                </View>
              );
            }}
          />

          <TouchableOpacity style={styles.button} onPress={onContinue}>
            <Text style={styles.buttonText}>Continue</Text>
          </TouchableOpacity>
        </View>
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  overlay: { flex: 1, justifyContent: 'flex-end', backgroundColor: 'rgba(0,0,0,0.6)' },
  sheet: {
    backgroundColor: colors.card,
    borderTopLeftRadius: 16,
    borderTopRightRadius: 16,
    maxHeight: '80%',
    padding: 16,
    paddingBottom: 36,
  },
  title: { color: colors.accent, fontSize: 22, fontWeight: '900', textAlign: 'center' },
  list: { flexGrow: 0, marginTop: 12 },
  row: { flexDirection: 'row', alignItems: 'center', paddingVertical: 8 },
  rowBody: { flex: 1, marginLeft: 14 },
  name: { color: colors.text, fontSize: 16, fontWeight: '800' },
  description: { color: colors.textMuted, fontSize: 13, marginTop: 2 },
  button: {
    backgroundColor: colors.accent,
    borderRadius: 10,
    paddingVertical: 16,
    alignItems: 'center',
    marginTop: 14,
  },
  buttonText: { color: colors.text, fontSize: 17, fontWeight: '800' },
});
