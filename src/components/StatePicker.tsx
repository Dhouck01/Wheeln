import React from 'react';
import { FlatList, Modal, Pressable, StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import { US_STATES } from '../constants/placeFilters';
import { colors } from '../constants/theme';

interface Props {
  visible: boolean;
  selected: string | null; // two-letter code, null = all states
  onSelect: (code: string | null) => void;
  onClose: () => void;
  allowAll?: boolean; // show the "All states" choice (default yes)
}

const OPTIONS: { code: string | null; name: string }[] = [
  { code: null, name: 'All states' },
  ...US_STATES,
];

// A panel that slides up with the list of states
export function StatePicker({ visible, selected, onSelect, onClose, allowAll = true }: Props) {
  const options = allowAll ? OPTIONS : OPTIONS.slice(1);
  return (
    <Modal visible={visible} transparent animationType="slide" onRequestClose={onClose}>
      <View style={styles.overlay}>
        <Pressable style={styles.backdrop} onPress={onClose} />
        <View style={styles.sheet}>
          <View style={styles.titleRow}>
            <Text style={styles.title}>State</Text>
            <TouchableOpacity onPress={onClose} accessibilityLabel="Close state list">
              <Text style={styles.close}>✕</Text>
            </TouchableOpacity>
          </View>
          <FlatList
            data={options}
            keyExtractor={(o) => o.code ?? 'all'}
            renderItem={({ item }) => (
              <TouchableOpacity
                style={styles.option}
                onPress={() => {
                  onSelect(item.code);
                  onClose();
                }}
              >
                <Text style={[styles.optionText, item.code === selected && styles.optionSelected]}>
                  {item.name}
                </Text>
              </TouchableOpacity>
            )}
          />
        </View>
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  overlay: { flex: 1, justifyContent: 'flex-end' },
  backdrop: { ...StyleSheet.absoluteFill, backgroundColor: 'rgba(0,0,0,0.6)' },
  sheet: {
    backgroundColor: colors.card,
    borderTopLeftRadius: 16,
    borderTopRightRadius: 16,
    height: '70%',
    paddingBottom: 24,
  },
  titleRow: {
    flexDirection: 'row',
    justifyContent: 'space-between',
    alignItems: 'center',
    padding: 16,
    borderBottomColor: colors.border,
    borderBottomWidth: 1,
  },
  title: { color: colors.text, fontSize: 17, fontWeight: '800' },
  close: { color: colors.textMuted, fontSize: 20 },
  option: { paddingHorizontal: 16, paddingVertical: 13 },
  optionText: { color: colors.text, fontSize: 16 },
  optionSelected: { color: colors.accent, fontWeight: '800' },
});
