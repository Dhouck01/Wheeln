import React from 'react';
import { ActivityIndicator, Image, StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import Ionicons from '@expo/vector-icons/Ionicons';
import { colors } from '../constants/theme';
import { UserSummary } from '../types';

export interface PersonAction {
  label: string;
  onPress: () => void;
  quiet?: boolean; // outlined instead of orange
}

interface Props {
  person: UserSummary;
  actions: PersonAction[];
  note?: string; // shown instead of buttons, e.g. "Friends"
  busy?: boolean;
  onMore?: () => void; // shows a ⋯ button
  onOpen?: () => void; // tapping the photo or name opens their profile
}

// One person with the buttons that apply to them
export function PersonRow({ person, actions, note, busy, onMore, onOpen }: Props) {
  return (
    <View style={styles.row}>
      <TouchableOpacity
        style={styles.who}
        onPress={onOpen}
        disabled={!onOpen}
        accessibilityLabel={onOpen ? `Open @${person.username}'s profile` : undefined}
      >
        {person.avatar_url ? (
          <Image source={{ uri: person.avatar_url }} style={styles.avatar} />
        ) : (
          <View style={[styles.avatar, styles.avatarFallback]}>
            <Text style={styles.initial}>{person.username.charAt(0).toUpperCase()}</Text>
          </View>
        )}
        <View style={styles.names}>
          <Text style={styles.username} numberOfLines={1}>
            @{person.username}
          </Text>
          {person.display_name !== person.username && (
            <Text style={styles.displayName} numberOfLines={1}>
              {person.display_name}
            </Text>
          )}
        </View>
      </TouchableOpacity>

      {busy ? (
        <ActivityIndicator color={colors.accent} />
      ) : (
        <>
          {!!note && <Text style={styles.note}>{note}</Text>}
          {actions.map((action) => (
            <TouchableOpacity
              key={action.label}
              style={[styles.button, action.quiet && styles.buttonQuiet]}
              onPress={action.onPress}
              accessibilityLabel={`${action.label} ${person.username}`}
            >
              <Text style={[styles.buttonText, action.quiet && styles.buttonTextQuiet]}>
                {action.label}
              </Text>
            </TouchableOpacity>
          ))}
          {onMore && (
            <TouchableOpacity
              style={styles.more}
              onPress={onMore}
              accessibilityLabel={`More options for ${person.username}`}
            >
              <Ionicons name="ellipsis-horizontal" size={18} color={colors.textMuted} />
            </TouchableOpacity>
          )}
        </>
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    backgroundColor: colors.card,
    borderRadius: 10,
    paddingHorizontal: 12,
    paddingVertical: 10,
    marginBottom: 6,
  },
  who: { flex: 1, flexDirection: 'row', alignItems: 'center' },
  avatar: { width: 40, height: 40, borderRadius: 20 },
  avatarFallback: { backgroundColor: colors.accent, alignItems: 'center', justifyContent: 'center' },
  initial: { color: colors.text, fontSize: 18, fontWeight: '800' },
  names: { flex: 1, marginLeft: 10, marginRight: 8 },
  username: { color: colors.text, fontSize: 15, fontWeight: '700' },
  displayName: { color: colors.textMuted, fontSize: 12, marginTop: 1 },
  note: { color: colors.textMuted, fontSize: 13, fontWeight: '700' },
  button: {
    backgroundColor: colors.accent,
    borderColor: colors.accent,
    borderWidth: 1,
    borderRadius: 8,
    paddingHorizontal: 12,
    paddingVertical: 8,
    marginLeft: 8,
  },
  more: { paddingLeft: 10, paddingVertical: 8 },
  buttonQuiet: { backgroundColor: 'transparent', borderColor: colors.inactive },
  buttonText: { color: colors.text, fontSize: 13, fontWeight: '700' },
  buttonTextQuiet: { color: colors.textMuted },
});
