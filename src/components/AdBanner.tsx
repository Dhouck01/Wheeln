import React from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useAuthStore } from '../store/authStore';
import { BANNER_HEIGHT } from '../constants/ads';
import { colors } from '../constants/theme';

// A banner ad at the bottom of a screen. Subscribers see nothing.
// For now this is a grey placeholder; the real Google AdMob banner replaces it
// once ads are connected (needs a development build, not Expo Go).
export function AdBanner() {
  const isPremium = useAuthStore((s) => s.isPremium);
  if (isPremium) return null;

  return (
    <View style={styles.banner} accessibilityLabel="Advertisement placeholder">
      <Text style={styles.text}>Ad placeholder · $1/month removes ads</Text>
    </View>
  );
}

const styles = StyleSheet.create({
  banner: {
    height: BANNER_HEIGHT,
    backgroundColor: '#2A2A2A',
    borderTopColor: colors.border,
    borderTopWidth: 1,
    alignItems: 'center',
    justifyContent: 'center',
  },
  text: { color: colors.textMuted, fontSize: 12, fontWeight: '700' },
});
