import React from 'react';
import { ActivityIndicator, StyleSheet, Text, TouchableOpacity, View } from 'react-native';
import { useAuth } from '../hooks/useAuth';
import { emailSupport, openWebPage } from '../lib/links';
import { PRIVACY_URL, TERMS_URL } from '../constants/legal';
import { colors } from '../constants/theme';

interface Props {
  accepted: boolean | null; // null = still checking
  accept: () => void;
  check: () => void;
  isSaving: boolean;
  error: string;
}

// Shown instead of the app until the current terms are agreed to
export function TermsScreen({ accepted, accept, check, isSaving, error }: Props) {
  const { signOut } = useAuth();

  return (
    <View style={styles.screen}>
      {accepted === null && error === '' ? (
        <ActivityIndicator size="large" color={colors.accent} />
      ) : (
        <>
          <Text style={styles.title}>Before you roll</Text>
          <Text style={styles.text}>
            Motorsport and off-road are risky. Place information comes from users and can be wrong.
            Abusive or objectionable posts are not allowed, and you must be at least 13.
          </Text>

          <TouchableOpacity onPress={() => openWebPage(TERMS_URL)}>
            <Text style={styles.link}>Read the Terms of Use</Text>
          </TouchableOpacity>
          <TouchableOpacity onPress={() => openWebPage(PRIVACY_URL)}>
            <Text style={styles.link}>Read the Privacy Policy</Text>
          </TouchableOpacity>
          <TouchableOpacity onPress={emailSupport}>
            <Text style={styles.link}>Contact us</Text>
          </TouchableOpacity>

          {error !== '' && <Text style={styles.error}>{error}</Text>}

          <TouchableOpacity
            style={[styles.button, isSaving && styles.buttonBusy]}
            onPress={accepted === null ? check : accept}
            disabled={isSaving}
          >
            {isSaving ? (
              <ActivityIndicator color={colors.text} />
            ) : (
              <Text style={styles.buttonText}>
                {accepted === null ? 'Try again' : 'I agree to the Terms and Privacy Policy'}
              </Text>
            )}
          </TouchableOpacity>

          <TouchableOpacity onPress={() => signOut().catch(() => {})} disabled={isSaving}>
            <Text style={styles.signOut}>Sign Out</Text>
          </TouchableOpacity>
        </>
      )}
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background, justifyContent: 'center', padding: 24 },
  title: { color: colors.accent, fontSize: 28, fontWeight: '900', marginBottom: 12 },
  text: { color: colors.text, fontSize: 16, lineHeight: 24, marginBottom: 16 },
  link: { color: colors.accent, fontSize: 16, fontWeight: '700', paddingVertical: 8 },
  error: { color: colors.error, fontSize: 14, marginTop: 12 },
  button: {
    backgroundColor: colors.accent,
    borderRadius: 10,
    paddingVertical: 16,
    paddingHorizontal: 12,
    alignItems: 'center',
    marginTop: 20,
  },
  buttonBusy: { opacity: 0.6 },
  buttonText: { color: colors.text, fontSize: 16, fontWeight: '800', textAlign: 'center' },
  signOut: { color: colors.textMuted, textAlign: 'center', fontWeight: '700', padding: 16 },
});
