import React, { useEffect, useState } from 'react';
import {
  ActivityIndicator,
  Alert,
  KeyboardAvoidingView,
  Modal,
  Platform,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
  View,
} from 'react-native';
import { usePlaceReport } from '../hooks/usePlaceReport';
import { MAX_PLACE_NOTE_LENGTH, PLACE_REPORT_REASONS } from '../constants/placeReports';
import { colors } from '../constants/theme';
import { PlaceReportReason } from '../types';

interface Props {
  visible: boolean;
  locationId: string;
  placeName: string;
  profileId: string | undefined;
  onClose: () => void;
}

// The slide-up for reporting a problem with a place
export function PlaceReportSheet({ visible, locationId, placeName, profileId, onClose }: Props) {
  const { send, isSending, error } = usePlaceReport(profileId);
  const [reason, setReason] = useState<PlaceReportReason | null>(null);
  const [note, setNote] = useState('');

  // Start fresh each time it opens
  useEffect(() => {
    if (visible) {
      setReason(null);
      setNote('');
    }
  }, [visible]);

  async function handleSend() {
    if (!reason) return;
    if (await send(locationId, reason, note)) {
      onClose();
      Alert.alert('Report sent', 'Thanks. We will take a look.');
    }
  }

  return (
    <Modal visible={visible} transparent animationType="slide" onRequestClose={onClose}>
      <KeyboardAvoidingView
        style={styles.overlay}
        behavior={Platform.OS === 'ios' ? 'padding' : undefined}
      >
        <View style={styles.sheet}>
          <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
            <Text style={styles.title}>Report a problem</Text>
            <Text style={styles.place} numberOfLines={2}>
              {placeName}
            </Text>

            {PLACE_REPORT_REASONS.map((r) => (
              <TouchableOpacity
                key={r.value}
                style={[styles.reason, r.value === reason && styles.reasonActive]}
                onPress={() => setReason(r.value)}
              >
                <Text style={styles.reasonText}>{r.label}</Text>
              </TouchableOpacity>
            ))}

            <TextInput
              style={styles.input}
              value={note}
              onChangeText={setNote}
              placeholder="Add details (optional)"
              placeholderTextColor={colors.inactive}
              maxLength={MAX_PLACE_NOTE_LENGTH}
              multiline
            />

            {error !== '' && <Text style={styles.error}>{error}</Text>}

            <View style={styles.buttons}>
              <TouchableOpacity style={styles.cancel} onPress={onClose} disabled={isSending}>
                <Text style={styles.cancelText}>Cancel</Text>
              </TouchableOpacity>
              <TouchableOpacity
                style={[styles.send, (!reason || isSending) && styles.sendDisabled]}
                onPress={handleSend}
                disabled={!reason || isSending}
              >
                {isSending ? (
                  <ActivityIndicator color={colors.text} />
                ) : (
                  <Text style={styles.sendText}>Send report</Text>
                )}
              </TouchableOpacity>
            </View>
          </ScrollView>
        </View>
      </KeyboardAvoidingView>
    </Modal>
  );
}

const styles = StyleSheet.create({
  overlay: { flex: 1, justifyContent: 'flex-end', backgroundColor: 'rgba(0,0,0,0.6)' },
  sheet: {
    backgroundColor: colors.card,
    borderTopLeftRadius: 16,
    borderTopRightRadius: 16,
    maxHeight: '90%',
    paddingBottom: 24,
  },
  content: { padding: 16 },
  title: { color: colors.text, fontSize: 18, fontWeight: '800' },
  place: { color: colors.textMuted, fontSize: 14, marginTop: 2, marginBottom: 12 },
  reason: {
    borderColor: colors.border,
    borderWidth: 1,
    borderRadius: 10,
    paddingHorizontal: 14,
    paddingVertical: 12,
    marginBottom: 8,
  },
  reasonActive: { borderColor: colors.accent, borderWidth: 2 },
  reasonText: { color: colors.text, fontSize: 15 },
  input: {
    backgroundColor: colors.background,
    borderColor: colors.border,
    borderWidth: 1,
    borderRadius: 10,
    color: colors.text,
    fontSize: 15,
    paddingHorizontal: 12,
    paddingVertical: 10,
    minHeight: 60,
    textAlignVertical: 'top',
  },
  error: { color: colors.error, fontSize: 13, marginTop: 8 },
  buttons: { flexDirection: 'row', justifyContent: 'flex-end', alignItems: 'center', marginTop: 14 },
  cancel: { paddingHorizontal: 16, paddingVertical: 11 },
  cancelText: { color: colors.textMuted, fontSize: 15, fontWeight: '700' },
  send: {
    backgroundColor: colors.accent,
    borderRadius: 10,
    paddingHorizontal: 18,
    paddingVertical: 11,
    minWidth: 120,
    alignItems: 'center',
  },
  sendDisabled: { opacity: 0.4 },
  sendText: { color: colors.text, fontSize: 15, fontWeight: '700' },
});
