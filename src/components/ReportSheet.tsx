import React from 'react';
import { KeyboardAvoidingView, Modal, Platform, StyleSheet, View } from 'react-native';
import { ReportForm } from './ReportForm';
import { useFeedStore } from '../store/feedStore';
import { colors } from '../constants/theme';

interface Props {
  postId: string | null; // null = sheet closed
  profileId: string | undefined;
  onClose: () => void;
}

// The slide-up for reporting a check-in
export function ReportSheet({ postId, profileId, onClose }: Props) {
  const removePost = useFeedStore((s) => s.removePost);

  return (
    <Modal visible={postId !== null} transparent animationType="slide" onRequestClose={onClose}>
      <KeyboardAvoidingView
        style={styles.overlay}
        behavior={Platform.OS === 'ios' ? 'padding' : undefined}
      >
        <View style={styles.sheet}>
          {postId !== null && (
            <ReportForm
              target={{ type: 'post', id: postId }}
              profileId={profileId}
              onCancel={onClose}
              onSent={() => {
                removePost(postId);
                onClose();
              }}
            />
          )}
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
});
