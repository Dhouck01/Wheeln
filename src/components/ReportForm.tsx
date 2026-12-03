import React, { useState } from 'react';
import {
  ActivityIndicator,
  Alert,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
  View,
} from 'react-native';
import { useReport } from '../hooks/useReport';
import { MAX_REPORT_NOTE_LENGTH, REPORT_REASONS } from '../constants/reports';
import { colors } from '../constants/theme';
import { ReportReason, ReportTarget } from '../types';

interface Props {
  target: ReportTarget;
  profileId: string | undefined;
  onSent: () => void;
  onCancel: () => void;
}

// Pick a reason, add an optional note, send. Used inside a slide-up panel.
export function ReportForm({ target, profileId, onSent, onCancel }: Props) {
  const { send, isSending, error } = useReport(profileId);
  const [reason, setReason] = useState<ReportReason | null>(null);
  const [note, setNote] = useState('');

  async function handleSend() {
    if (!reason) return;
    if (await send(target, reason, note)) {
      onSent();
      Alert.alert('Report sent', 'Thanks. It is now hidden from you while we review it.');
    }
  }

  return (
    <ScrollView
      style={styles.form}
      contentContainerStyle={styles.content}
      keyboardShouldPersistTaps="handled"
    >
      <Text style={styles.title}>
        Report this {target.type === 'post' ? 'check-in' : 'comment'}
      </Text>

      {REPORT_REASONS.map((r) => {
        const active = r.value === reason;
        return (
          <TouchableOpacity
            key={r.value}
            style={[styles.reason, active && styles.reasonActive]}
            onPress={() => setReason(r.value)}
          >
            <Text style={styles.reasonText}>{r.label}</Text>
          </TouchableOpacity>
        );
      })}

      <TextInput
        style={styles.input}
        value={note}
        onChangeText={setNote}
        placeholder="Add a note (optional)"
        placeholderTextColor={colors.inactive}
        maxLength={MAX_REPORT_NOTE_LENGTH}
        multiline
      />

      {error !== '' && <Text style={styles.error}>{error}</Text>}

      <View style={styles.buttons}>
        <TouchableOpacity style={styles.cancel} onPress={onCancel} disabled={isSending}>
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
  );
}

const styles = StyleSheet.create({
  form: { flexGrow: 0, flexShrink: 1 },
  content: { padding: 16 },
  title: { color: colors.text, fontSize: 18, fontWeight: '800', marginBottom: 12 },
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
