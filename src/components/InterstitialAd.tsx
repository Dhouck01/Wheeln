import React from 'react';
import { Modal, StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import { colors } from '../constants/theme';

interface Props {
  visible: boolean;
  onClose: () => void;
}

// A full-screen ad after every 5th check-in (free users only).
// For now a grey placeholder; the real Google AdMob ad replaces it later.
export function InterstitialAd({ visible, onClose }: Props) {
  return (
    <Modal visible={visible} animationType="fade" onRequestClose={onClose}>
      <View style={styles.screen}>
        <Text style={styles.label}>Ad placeholder</Text>
        <Text style={styles.note}>A full-screen ad shows here after every 5th check-in.</Text>
        <TouchableOpacity style={styles.close} onPress={onClose}>
          <Text style={styles.closeText}>Close</Text>
        </TouchableOpacity>
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: '#2A2A2A', alignItems: 'center', justifyContent: 'center', padding: 24 },
  label: { color: colors.text, fontSize: 24, fontWeight: '900' },
  note: { color: colors.textMuted, fontSize: 14, textAlign: 'center', marginTop: 8 },
  close: {
    backgroundColor: colors.accent,
    borderRadius: 10,
    paddingHorizontal: 32,
    paddingVertical: 12,
    marginTop: 28,
  },
  closeText: { color: colors.text, fontSize: 16, fontWeight: '800' },
});
