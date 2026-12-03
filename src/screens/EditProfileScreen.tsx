import React, { useEffect, useRef, useState } from 'react';
import {
  ActivityIndicator,
  Image,
  KeyboardAvoidingView,
  Platform,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  TouchableOpacity,
  View,
} from 'react-native';
import { NativeStackScreenProps } from '@react-navigation/native-stack';
import { useAuth } from '../hooks/useAuth';
import { useEditProfile, useMyProfile } from '../hooks/useMyProfile';
import { MAX_BIO_LENGTH, MAX_DISPLAY_NAME_LENGTH, colors } from '../constants/theme';
import { RootStackParamList } from '../types';

type Props = NativeStackScreenProps<RootStackParamList, 'EditProfile'>;

export function EditProfileScreen({ navigation }: Props) {
  const { user } = useAuth();
  const { profile, error: loadError, reload } = useMyProfile();
  const { photoUri, pickPhoto, save, isSaving, error } = useEditProfile(profile?.id);
  const [displayName, setDisplayName] = useState('');
  const [bio, setBio] = useState('');
  const isFilled = useRef(false);

  // Put the saved values in the boxes once, so a reload never undoes your typing
  useEffect(() => {
    if (!profile || isFilled.current) return;
    isFilled.current = true;
    setDisplayName(profile.display_name);
    setBio(profile.bio ?? '');
  }, [profile]);

  async function handleSave() {
    const saved = await save({ displayName, bio });
    // Only go back if this screen is still the one on top
    if (saved && navigation.isFocused()) navigation.goBack();
  }

  if (!profile) {
    return (
      <View style={styles.screen}>
        {loadError !== '' ? (
          <TouchableOpacity onPress={reload}>
            <Text style={styles.error}>{loadError} Tap to retry.</Text>
          </TouchableOpacity>
        ) : (
          <ActivityIndicator size="large" color={colors.accent} style={styles.spinner} />
        )}
      </View>
    );
  }

  const shownPhoto = photoUri ?? profile.avatar_url;

  return (
    <KeyboardAvoidingView
      style={styles.screen}
      behavior={Platform.OS === 'ios' ? 'padding' : undefined}
      keyboardVerticalOffset={90}
    >
      <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
        <View style={styles.photoBox}>
          {shownPhoto ? (
            <Image source={{ uri: shownPhoto }} style={styles.avatar} />
          ) : (
            <View style={[styles.avatar, styles.avatarFallback]}>
              <Text style={styles.initial}>{profile.username.charAt(0).toUpperCase()}</Text>
            </View>
          )}
          <View style={styles.photoButtons}>
            <TouchableOpacity onPress={() => pickPhoto('camera')} disabled={isSaving}>
              <Text style={styles.link}>Take photo</Text>
            </TouchableOpacity>
            <TouchableOpacity onPress={() => pickPhoto('library')} disabled={isSaving}>
              <Text style={styles.link}>Choose photo</Text>
            </TouchableOpacity>
          </View>
        </View>

        <Text style={styles.label}>Name</Text>
        <TextInput
          style={styles.input}
          value={displayName}
          onChangeText={setDisplayName}
          maxLength={MAX_DISPLAY_NAME_LENGTH}
          editable={!isSaving}
        />

        <Text style={styles.label}>
          Bio ({bio.length}/{MAX_BIO_LENGTH})
        </Text>
        <TextInput
          style={[styles.input, styles.bioInput]}
          value={bio}
          onChangeText={setBio}
          maxLength={MAX_BIO_LENGTH}
          multiline
          placeholder="What do you drive or ride?"
          placeholderTextColor={colors.inactive}
          editable={!isSaving}
        />

        <Text style={styles.label}>Username</Text>
        <Text style={styles.fixed}>@{profile.username}</Text>
        <Text style={styles.label}>Email (only you see this)</Text>
        <Text style={styles.fixed}>{user?.email}</Text>

        {error !== '' && <Text style={styles.error}>{error}</Text>}

        <TouchableOpacity
          style={[styles.save, isSaving && styles.saveDisabled]}
          onPress={handleSave}
          disabled={isSaving}
        >
          {isSaving ? (
            <ActivityIndicator color={colors.text} />
          ) : (
            <Text style={styles.saveText}>Save</Text>
          )}
        </TouchableOpacity>

        <TouchableOpacity
          style={styles.deleteLink}
          onPress={() => navigation.navigate('DeleteAccount')}
          disabled={isSaving}
        >
          <Text style={styles.deleteText}>Delete account</Text>
        </TouchableOpacity>
      </ScrollView>
    </KeyboardAvoidingView>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, backgroundColor: colors.background },
  content: { padding: 16, paddingBottom: 40 },
  spinner: { marginTop: 48 },
  photoBox: { alignItems: 'center', marginBottom: 8 },
  avatar: { width: 112, height: 112, borderRadius: 56 },
  avatarFallback: { backgroundColor: colors.accent, alignItems: 'center', justifyContent: 'center' },
  initial: { color: colors.text, fontSize: 46, fontWeight: '800' },
  photoButtons: { flexDirection: 'row', gap: 24, marginTop: 12 },
  link: { color: colors.accent, fontSize: 15, fontWeight: '700', paddingVertical: 6 },
  label: { color: colors.textMuted, fontSize: 13, fontWeight: '700', marginTop: 16, marginBottom: 6 },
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
  bioInput: { minHeight: 90, textAlignVertical: 'top' },
  fixed: { color: colors.text, fontSize: 16 },
  error: { color: colors.error, fontSize: 14, textAlign: 'center', marginTop: 16 },
  save: {
    backgroundColor: colors.accent,
    borderRadius: 10,
    paddingVertical: 14,
    alignItems: 'center',
    marginTop: 24,
  },
  deleteLink: { alignSelf: 'center', padding: 12, marginTop: 24 },
  deleteText: { color: colors.error, fontSize: 14, fontWeight: '700' },
  saveDisabled: { opacity: 0.6 },
  saveText: { color: colors.text, fontSize: 16, fontWeight: '800' },
});
