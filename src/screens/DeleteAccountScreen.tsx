import React, { useState } from 'react';
import {
  ActivityIndicator,
  KeyboardAvoidingView,
  Platform,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
} from 'react-native';
import { useDeleteAccount } from '../hooks/useDeleteAccount';
import { colors } from '../constants/theme';

const CONFIRM_WORD = 'DELETE';

export function DeleteAccountScreen() {
  const { deleteAccount, isDeleting, error } = useDeleteAccount();
  const [typed, setTyped] = useState('');
  const isReady = typed.trim().toUpperCase() === CONFIRM_WORD && !isDeleting;

  return (
    <KeyboardAvoidingView
      style={styles.screen}
      behavior={Platform.OS === 'ios' ? 'padding' : undefined}
      keyboardVerticalOffset={90}
    >
      <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
        <Text style={styles.warning}>This cannot be undone.</Text>
        <Text style={styles.text}>Deleting your account permanently removes:</Text>
        <Text style={styles.text}>
          • Your login and profile{'\n'}• Your check-ins, comments and likes{'\n'}• Your photos
          {'\n'}• Your friends, blocks, reports and badges
        </Text>
        <Text style={styles.text}>
          Trails and places you added stay, without your name on them.
        </Text>

        <Text style={styles.label}>Type {CONFIRM_WORD} to confirm</Text>
        <TextInput
          style={styles.input}
          value={typed}
          onChangeText={setTyped}
          autoCapitalize="characters"
          autoCorrect={false}
          editable={!isDeleting}
        />

        {error !== '' && <Text style={styles.error}>{error}</Text>}

        <TouchableOpacity
          style={[styles.button, !isReady && styles.buttonDisabled]}
          onPress={deleteAccount}
          disabled={!isReady}
        >
          {isDeleting ? (
            <ActivityIndicator color={colors.text} />
          ) : (
            <Text style={styles.buttonText}>Delete my account</Text>
          )}
        </TouchableOpacity>
      </ScrollView>
    </KeyboardAvoidingView>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  content: { padding: 16, paddingBottom: 40 },
  warning: { color: colors.error, fontSize: 18, fontWeight: '800', marginBottom: 12 },
  text: { color: colors.text, fontSize: 15, lineHeight: 23, marginBottom: 12 },
  label: { color: colors.textMuted, fontSize: 13, fontWeight: '700', marginTop: 12, marginBottom: 6 },
  input: {
    backgroundColor: colors.card,
    borderColor: colors.border,
    borderWidth: 1,
    borderRadius: 10,
    color: colors.text,
    fontSize: 16,
    paddingHorizontal: 14,
    paddingVertical: 12,
  },
  error: { color: colors.error, fontSize: 14, textAlign: 'center', marginTop: 16 },
  button: {
    backgroundColor: colors.error,
    borderRadius: 10,
    paddingVertical: 14,
    alignItems: 'center',
    marginTop: 24,
  },
  buttonDisabled: { opacity: 0.4 },
  buttonText: { color: colors.text, fontSize: 16, fontWeight: '800' },
});
